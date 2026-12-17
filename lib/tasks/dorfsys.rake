namespace :dorfsys do
  desc "Make a new ES256 key pair for DorfSys tokens (DORFSYS_TOKEN_PRIVATE_KEY / DORFSYS_TOKEN_KEY_ID)"
  task token_key: :environment do
    key = OpenSSL::PKey::EC.generate("prime256v1")
    kid = "aghour-#{Time.current.strftime('%Y%m%d')}"
    puts "DORFSYS_TOKEN_KEY_ID=#{kid}", "", "DORFSYS_TOKEN_PRIVATE_KEY (keep secret):", key.to_pem, ""
    puts "Public key for DorfSys's AGHOUR_TOKEN_PUBLIC_KEYS, under kid #{kid}:", key.public_to_pem
  end

  desc "Print the public key of the configured DorfSys token key, for DorfSys"
  task token_public_key: :environment do
    abort "DORFSYS_TOKEN_PRIVATE_KEY and DORFSYS_TOKEN_KEY_ID are not set" unless DorfsysToken.configured?

    puts "kid: #{DorfsysToken.key_id}", DorfsysToken.public_key_pem
  end
end
