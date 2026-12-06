require "rails_helper"

RSpec.describe ImageMetadata do
  # A recognisable GPS latitude (30° 17' 54.32"), so its bytes can be looked for afterwards.
  def latitude = [ 30, 1, 17, 1, 5432, 100 ].pack("V6").b

  # EXIF (little-endian TIFF): IFD0 with Orientation = 6 and a pointer to a GPS IFD holding
  # GPSLatitudeRef "N" and GPSLatitude (three rationals stored out of line).
  def exif_app1
    ifd0 = [ 2 ].pack("v") +
           [ 0x0112, 3, 1, 6 ].pack("vvVV") +
           [ 0x8825, 4, 1, 38 ].pack("vvVV") + [ 0 ].pack("V")
    gps = [ 2 ].pack("v") +
          [ 0x0001, 2, 2 ].pack("vvV") + "N\0\0\0".b +
          [ 0x0002, 5, 3, 68 ].pack("vvVV") + [ 0 ].pack("V")
    tiff = "II".b + [ 42, 8 ].pack("vV") + ifd0 + gps + latitude
    payload = "Exif\0\0".b + tiff
    "\xFF\xE1".b + [ payload.bytesize + 2 ].pack("n") + payload
  end

  def xmp_app1
    payload = "http://ns.adobe.com/xap/1.0/\0<x:xmpmeta exif:GPSLatitude=\"30,17.9N\"/>".b
    "\xFF\xE1".b + [ payload.bytesize + 2 ].pack("n") + payload
  end

  # The fixture with our EXIF and an XMP block in place of the ones it came with.
  def jpeg_with_gps
    original = file_fixture("photo.jpg").binread
    segments = []
    pos = 2
    loop do
      marker = original.getbyte(pos + 1)
      break segments << [ marker, original.byteslice(pos..) ] if marker == 0xDA

      length = original.byteslice(pos + 2, 2).unpack1("n")
      segments << [ marker, original.byteslice(pos, 2 + length) ]
      pos += 2 + length
    end
    app0 = segments.find { _1[0] == 0xE0 }[1]
    rest = segments.reject { [ 0xE0, 0xE1 ].include?(_1[0]) }.map(&:last)
    "\xFF\xD8".b + app0 + exif_app1 + xmp_app1 + rest.join
  end

  def tiff_of(jpeg)
    start = jpeg.index("Exif\0\0".b)
    start && jpeg.byteslice(start + 6..)
  end

  describe "JPEG" do
    it "blanks the GPS data and keeps the orientation" do
      input = jpeg_with_gps
      expect(input).to include(latitude)

      output = described_class.strip(input, "image/jpeg")

      expect(output).not_to include(latitude)
      expect(output).not_to include("N\0\0\0".b)
      tiff = tiff_of(output)
      expect(tiff.byteslice(8, 2).unpack1("v")).to eq(2) # IFD0 still has its two entries
      expect(tiff.byteslice(10, 12).unpack("vvVV")).to eq([ 0x0112, 3, 1, 6 ]) # orientation kept
      expect(tiff.byteslice(38, 2).unpack1("v")).to eq(0) # the GPS IFD is empty
    end

    it "drops XMP, IPTC and comments, and keeps the image data" do
      input = jpeg_with_gps
      output = described_class.strip(input, "image/jpeg")

      expect(output).not_to include("GPSLatitude")
      expect(output).not_to include("\xFF\xED".b)
      expect(output.byteslice(output.index("\xFF\xDA".b)..)).to eq(input.byteslice(input.index("\xFF\xDA".b)..))
      expect(Marcel::MimeType.for(StringIO.new(output))).to eq("image/jpeg")
    end

    it "drops an EXIF block it cannot read rather than keep it" do
      broken = jpeg_with_gps.sub("II*\0".b, "XX*\0".b)

      output = described_class.strip(broken, "image/jpeg")

      expect(output).not_to include("Exif\0\0".b)
      expect(output).not_to include(latitude)
    end

    it "returns bytes it cannot parse unchanged" do
      expect(described_class.strip("\xFF\xD8garbage".b, "image/jpeg")).to eq("\xFF\xD8garbage".b)
      expect(described_class.strip("hello", "text/plain")).to eq("hello")
    end
  end

  describe "PNG" do
    def chunk(type, data)
      [ data.bytesize ].pack("N") + type.b + data.b + [ Zlib.crc32(type + data) ].pack("N")
    end

    it "drops the EXIF and text chunks and keeps the image" do
      original = file_fixture("receipt.png").binread
      ihdr_end = 8 + 12 + original.byteslice(8, 4).unpack1("N")
      tagged = original.byteslice(0, ihdr_end) + chunk("eXIf", "II*\0GPS") + chunk("tEXt", "Location\0Aghour 30.29N") +
               chunk("iTXt", "XML:com.adobe.xmp\0\0\0\0\0<x:xmpmeta/>") + original.byteslice(ihdr_end..)

      output = described_class.strip(tagged, "image/png")

      expect(output).to eq(described_class.strip(original, "image/png"))
      expect(output).not_to include("Aghour 30.29N", "xmpmeta", "eXIf")
      expect(output).to end_with(chunk("IEND", ""))
    end
  end

  describe "WebP" do
    def riff_chunk(fourcc, data)
      fourcc.b + [ data.bytesize ].pack("V") + data.b + (data.bytesize.odd? ? "\0".b : "".b)
    end

    it "drops the EXIF and XMP chunks and clears their flags" do
      vp8x = riff_chunk("VP8X", [ 0x0C | 0x10 ].pack("C") + "\0" * 9)
      body = "WEBP".b + vp8x + riff_chunk("VP8L", "image") + riff_chunk("EXIF", "II*\0GPS30N") + riff_chunk("XMP ", "<x:xmpmeta/>")
      webp = "RIFF".b + [ body.bytesize ].pack("V") + body

      output = described_class.strip(webp, "image/webp")

      expect(output).not_to include("GPS30N", "xmpmeta")
      expect(output.byteslice(4, 4).unpack1("V")).to eq(output.bytesize - 8)
      expect(output.getbyte(20)).to eq(0x10) # VP8X flags: alpha kept, EXIF and XMP cleared
      expect(output).to include(riff_chunk("VP8L", "image"))
    end
  end
end
