# Removes metadata that can identify where a photo was taken, from the bytes of an upload, before
# it is stored. Pure Ruby: no image library, nothing decoded or re-encoded.
#
# - JPEG: the GPS section of the EXIF block is blanked in place, so orientation and the rest still
#   read as before (a photo does not turn sideways). XMP (which can repeat the location), IPTC and
#   comments are dropped. An EXIF block that cannot be read safely is dropped whole.
# - PNG: the eXIf chunk and the text chunks (tEXt, zTXt, iTXt, which carry XMP) are dropped.
# - WebP: the EXIF and XMP chunks are dropped and the VP8X flags updated.
#
# Anything it cannot parse comes back unchanged; ImageValidation still checks type and size.
module ImageMetadata
  JPEG_SOI = "\xFF\xD8".b
  PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b
  EXIF_HEADER = "Exif\0\0".b
  PNG_DROPPED_CHUNKS = %w[ eXIf tEXt zTXt iTXt ].freeze
  WEBP_DROPPED_CHUNKS = [ "EXIF", "XMP " ].freeze
  GPS_IFD_TAG = 0x8825
  # Bytes per value of each TIFF field type.
  TIFF_TYPE_SIZES = { 1 => 1, 2 => 1, 3 => 2, 4 => 4, 5 => 8, 6 => 1, 7 => 1, 8 => 2, 9 => 4, 10 => 8, 11 => 4, 12 => 8 }.freeze

  module_function

  def strip(data, content_type)
    data = data.b
    case content_type
    when "image/jpeg", "image/jpg" then strip_jpeg(data)
    when "image/png" then strip_png(data)
    when "image/webp" then strip_webp(data)
    else data
    end
  end

  # Strips an uploaded file in place (ActionDispatch::Http::UploadedFile, typed already).
  def strip_upload!(file)
    io = file.tempfile
    io.rewind
    original = io.read
    stripped = strip(original, file.content_type)
    if stripped != original
      io.rewind
      io.truncate(0)
      io.write(stripped)
      io.flush
    end
    io.rewind
    file
  end

  # --- JPEG: a run of segments (FF marker, 2-byte big-endian length) until the scan starts --------

  def strip_jpeg(data)
    return data unless data.start_with?(JPEG_SOI)

    out = JPEG_SOI.dup
    pos = 2
    while pos + 4 <= data.bytesize
      return data unless data.getbyte(pos) == 0xFF

      marker = data.getbyte(pos + 1)
      if marker == 0xFF # fill byte
        pos += 1
        next
      end
      # Start of scan or end of image: the rest is image data.
      return out << data.byteslice(pos..) if marker == 0xDA || marker == 0xD9

      length = data.byteslice(pos + 2, 2).unpack1("n")
      segment = data.byteslice(pos, 2 + length)
      return data if length < 2 || segment.bytesize < 2 + length

      out << jpeg_segment(marker, segment)
      pos += 2 + length
    end
    data
  end

  def jpeg_segment(marker, segment)
    payload = segment.byteslice(4..)
    case marker
    when 0xE1 # APP1: EXIF or XMP
      return "".b unless payload.start_with?(EXIF_HEADER)

      tiff = blank_gps(payload.byteslice(EXIF_HEADER.bytesize..))
      tiff ? segment.byteslice(0, 4) + EXIF_HEADER + tiff : "".b
    when 0xED, 0xFE then "".b # APP13 (Photoshop / IPTC), comment
    else segment
    end
  end

  # Zeroes the GPS IFD (its entries and the values they point to) and leaves it empty. Returns the
  # new TIFF bytes, or nil when the block is malformed.
  def blank_gps(tiff)
    tiff = tiff.dup
    short, long = case tiff.byteslice(0, 2)
    when "II" then %w[ v V ]
    when "MM" then %w[ n N ]
    else return nil
    end
    read = ->(offset, size, format) {
      bytes = tiff.byteslice(offset, size)
      raise ArgumentError, "truncated EXIF" if offset.negative? || bytes.nil? || bytes.bytesize < size

      bytes.unpack1(format)
    }
    zero = ->(offset, size) {
      raise ArgumentError, "truncated EXIF" if offset.negative? || offset + size > tiff.bytesize

      tiff[offset, size] = "\0".b * size
    }

    ifd0 = read.(4, 4, long)
    gps = (0...read.(ifd0, 2, short)).map { |i| ifd0 + 2 + (12 * i) }
                                      .find { |entry| read.(entry, 2, short) == GPS_IFD_TAG }
    return tiff unless gps

    gps_ifd = read.(gps + 8, 4, long)
    count = read.(gps_ifd, 2, short)
    count.times do |i|
      entry = gps_ifd + 2 + (12 * i)
      size = TIFF_TYPE_SIZES.fetch(read.(entry + 2, 2, short), 1) * read.(entry + 4, 4, long)
      zero.(read.(entry + 8, 4, long), size) if size > 4
    end
    zero.(gps_ifd, 2 + (12 * count) + 4) # count, entries, next-IFD pointer: an empty IFD
    tiff
  rescue ArgumentError
    nil
  end

  # --- PNG: signature, then chunks of length (4, big-endian), type (4), data, CRC (4) -------------

  def strip_png(data)
    return data unless data.start_with?(PNG_SIGNATURE)

    out = PNG_SIGNATURE.dup
    pos = PNG_SIGNATURE.bytesize
    while pos + 12 <= data.bytesize
      length = data.byteslice(pos, 4).unpack1("N")
      type = data.byteslice(pos + 4, 4)
      chunk = data.byteslice(pos, 12 + length)
      return data if chunk.bytesize < 12 + length

      out << chunk unless PNG_DROPPED_CHUNKS.include?(type)
      pos += 12 + length
      return out if type == "IEND"
    end
    data
  end

  # --- WebP: RIFF size WEBP, then chunks of FourCC, size (4, little-endian), data, padding --------

  def strip_webp(data)
    return data unless data.byteslice(0, 4) == "RIFF" && data.byteslice(8, 4) == "WEBP"

    chunks = []
    pos = 12
    while pos + 8 <= data.bytesize
      size = data.byteslice(pos + 4, 4).unpack1("V")
      padded = size + (size.odd? ? 1 : 0)
      chunk = data.byteslice(pos, 8 + padded)
      return data if chunk.bytesize < 8 + size

      chunks << chunk
      pos += 8 + padded
    end
    return data if chunks.none? { WEBP_DROPPED_CHUNKS.include?(_1.byteslice(0, 4)) }

    kept = chunks.reject { WEBP_DROPPED_CHUNKS.include?(_1.byteslice(0, 4)) }.map do |chunk|
      next chunk unless chunk.byteslice(0, 4) == "VP8X"

      chunk = chunk.dup
      chunk.setbyte(8, chunk.getbyte(8) & ~0x0C) # clear the EXIF (0x08) and XMP (0x04) flags
      chunk
    end
    body = "WEBP".b + kept.join
    "RIFF".b + [ body.bytesize ].pack("V") + body
  end
end
