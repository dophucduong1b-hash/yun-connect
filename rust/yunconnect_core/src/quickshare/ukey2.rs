use crate::quickshare::proto::{
    ukey2_type, DeviceToDeviceMessage, EcP256PublicKey, GcmMetadata, GenericPublicKey, HeaderAndBody,
    SecureHeader, SecureMessage, Ukey2ClientFinished, Ukey2ClientInit, Ukey2Message,
    Ukey2ServerInit, HANDSHAKE_CIPHER_P256_SHA512,
};
use aes::cipher::{block_padding::Pkcs7, BlockDecryptMut, BlockEncryptMut, KeyIvInit};
use aes::Aes256;
use hkdf::Hkdf;
use hmac::{Hmac, Mac};
use p256::ecdh::EphemeralSecret;
use p256::elliptic_curve::sec1::ToEncodedPoint;
use p256::PublicKey;
use prost::Message;
use rand::rngs::OsRng;
use rand::RngCore;
use sha2::{Digest, Sha256, Sha512};

type Aes256CbcEnc = cbc::Encryptor<Aes256>;
type Aes256CbcDec = cbc::Decryptor<Aes256>;
type HmacSha256 = Hmac<Sha256>;

/// Ngữ cảnh mã hóa hai chiều sau khi hoàn tất bắt tay UKEY2 P-256 (`D2DConnectionContextV1`).
pub struct D2DSession {
    pub encode_key: [u8; 32],
    pub decode_key: [u8; 32],
    pub encode_seq: i32,
    pub decode_seq: i32,
    pub pin_code: String,
    pub auth_string: Vec<u8>,
}

impl D2DSession {
    /// Tạo mã PIN 4 chữ số khớp thuật toán cuộn đa thức mod 9973 của Google Nearby Share / NearDrop.
    pub fn pin_from_auth_string(auth: &[u8]) -> String {
        let mut hash: i32 = 0;
        let mut multiplier: i32 = 1;
        for &b in auth {
            let signed = (b as i8) as i32;
            hash = (hash + signed * multiplier) % 9973;
            multiplier = (multiplier * 31) % 9973;
        }
        format!("{:04}", hash.abs())
    }

    pub fn encrypt_frame(&mut self, plaintext: &[u8]) -> Result<Vec<u8>, String> {
        self.encode_seq += 1;
        let d2d = DeviceToDeviceMessage {
            message: Some(plaintext.to_vec()),
            sequence_number: Some(self.encode_seq),
        };
        let d2d_bytes = d2d.encode_to_vec();

        let (enc_key, sig_key) = derive_message_keys(&self.encode_key);
        let mut iv = [0u8; 16];
        OsRng.fill_bytes(&mut iv);

        let ciphertext = Aes256CbcEnc::new_from_slices(&enc_key, &iv)
            .map_err(|e| format!("AES init failed: {e}"))?
            .encrypt_padded_vec_mut::<Pkcs7>(&d2d_bytes);

        let gcm_meta = GcmMetadata {
            r#type: 12, // DEVICE_TO_DEVICE_MESSAGE
            version: Some(1),
        };
        let header = SecureHeader {
            signature_scheme: 1,  // HMAC_SHA256
            encryption_scheme: 2, // AES_256_CBC
            verification_key_id: None,
            decryption_key_id: None,
            iv: Some(iv.to_vec()),
            public_metadata: Some(gcm_meta.encode_to_vec()),
        };
        let hb_bytes = HeaderAndBody {
            header,
            body: ciphertext,
        }
        .encode_to_vec();

        let mut mac = <HmacSha256 as Mac>::new_from_slice(&sig_key)
            .map_err(|e| format!("HMAC init failed: {e}"))?;
        mac.update(&hb_bytes);
        let tag = mac.finalize().into_bytes().to_vec();

        Ok(SecureMessage {
            header_and_body: hb_bytes,
            signature: tag,
        }
        .encode_to_vec())
    }

    pub fn decrypt_frame(&mut self, raw_secure_msg: &[u8]) -> Result<Vec<u8>, String> {
        let secure_msg = SecureMessage::decode(raw_secure_msg)
            .map_err(|e| format!("Decode SecureMessage failed: {e}"))?;

        let (_, sig_key) = derive_message_keys(&self.decode_key);
        let mut mac = <HmacSha256 as Mac>::new_from_slice(&sig_key)
            .map_err(|e| format!("HMAC init failed: {e}"))?;
        mac.update(&secure_msg.header_and_body);
        mac.verify_slice(&secure_msg.signature)
            .map_err(|_| "SecureMessage HMAC verification failed".to_string())?;

        let hb = HeaderAndBody::decode(secure_msg.header_and_body.as_slice())
            .map_err(|e| format!("Decode HeaderAndBody failed: {e}"))?;
        let iv = hb
            .header
            .iv
            .as_deref()
            .ok_or_else(|| "Missing IV in SecureHeader".to_string())?;
        let (enc_key, _) = derive_message_keys(&self.decode_key);

        let decrypted = Aes256CbcDec::new_from_slices(&enc_key, iv)
            .map_err(|e| format!("AES dec init failed: {e}"))?
            .decrypt_padded_vec_mut::<Pkcs7>(&hb.body)
            .map_err(|e| format!("AES dec failed: {e}"))?;

        let d2d = DeviceToDeviceMessage::decode(decrypted.as_slice())
            .map_err(|e| format!("Decode DeviceToDeviceMessage failed: {e}"))?;
        self.decode_seq += 1;
        if let Some(seq) = d2d.sequence_number {
            if seq != self.decode_seq {
                return Err(format!(
                    "Sequence mismatch: expected {}, got {seq}",
                    self.decode_seq
                ));
            }
        }
        Ok(d2d.message.unwrap_or_default())
    }
}

/// Máy trạng thái bắt tay UKEY2 phía Server (Receiver).
pub struct Ukey2ServerHandshake {
    client_init_raw: Vec<u8>,
    commitment: Vec<u8>,
    secret: EphemeralSecret,
    server_init_raw: Vec<u8>,
}

impl Ukey2ServerHandshake {
    pub fn process_client_init(client_init_frame_bytes: &[u8]) -> Result<(Self, Vec<u8>), String> {
        let outer = Ukey2Message::decode(client_init_frame_bytes)
            .map_err(|e| format!("Decode Ukey2Message failed: {e}"))?;
        if outer.message_type != Some(ukey2_type::CLIENT_INIT) {
            return Err("Expected UKEY2 CLIENT_INIT".to_string());
        }
        let client_init = Ukey2ClientInit::decode(outer.message_data.unwrap_or_default().as_slice())
            .map_err(|e| format!("Decode ClientInit failed: {e}"))?;

        let commitment = client_init
            .cipher_commitments
            .into_iter()
            .find(|c| c.handshake_cipher == Some(HANDSHAKE_CIPHER_P256_SHA512))
            .and_then(|c| c.commitment)
            .ok_or_else(|| "Client does not support P256_SHA512".to_string())?;

        let secret = EphemeralSecret::random(&mut OsRng);
        let pub_key = PublicKey::from(&secret);
        let generic_pk = encode_p256_generic_key(&pub_key)?;

        let mut random = [0u8; 32];
        OsRng.fill_bytes(&mut random);

        let server_init = Ukey2ServerInit {
            version: Some(1),
            random: Some(random.to_vec()),
            handshake_cipher: Some(HANDSHAKE_CIPHER_P256_SHA512),
            public_key: Some(generic_pk.encode_to_vec()),
        };

        let server_init_outer = Ukey2Message {
            message_type: Some(ukey2_type::SERVER_INIT),
            message_data: Some(server_init.encode_to_vec()),
        };
        let server_init_raw = server_init_outer.encode_to_vec();

        Ok((
            Self {
                client_init_raw: client_init_frame_bytes.to_vec(),
                commitment,
                secret,
                server_init_raw: server_init_raw.clone(),
            },
            server_init_raw,
        ))
    }

    pub fn process_client_finished(self, client_finish_frame_bytes: &[u8]) -> Result<D2DSession, String> {
        let commit_check = Sha512::digest(client_finish_frame_bytes);
        if commit_check.as_slice() != self.commitment.as_slice() {
            return Err("UKEY2 commitment SHA-512 mismatch".to_string());
        }

        let outer = Ukey2Message::decode(client_finish_frame_bytes)
            .map_err(|e| format!("Decode UKEY2 ClientFinished failed: {e}"))?;
        if outer.message_type != Some(ukey2_type::CLIENT_FINISH) {
            return Err("Expected UKEY2 CLIENT_FINISH".to_string());
        }
        let finished = Ukey2ClientFinished::decode(outer.message_data.unwrap_or_default().as_slice())
            .map_err(|e| format!("Decode ClientFinished body failed: {e}"))?;
        let generic_pk = GenericPublicKey::decode(finished.public_key.unwrap_or_default().as_slice())
            .map_err(|e| format!("Decode Client GenericPublicKey failed: {e}"))?;

        let ec = generic_pk
            .ec_p256_public_key
            .ok_or_else(|| "Missing EC P-256 public key".to_string())?;
        let peer_pub = decode_p256_coords(&ec.x, &ec.y)?;

        let shared = self.secret.diffie_hellman(&peer_pub);
        let dhs = Sha256::digest(shared.raw_secret_bytes());

        let mut m1_m2 = Vec::with_capacity(self.client_init_raw.len() + self.server_init_raw.len());
        m1_m2.extend_from_slice(&self.client_init_raw);
        m1_m2.extend_from_slice(&self.server_init_raw);

        let hk_auth = Hkdf::<Sha256>::new(Some(b"UKEY2 v1 auth"), &dhs);
        let mut auth_string = vec![0u8; 32];
        hk_auth
            .expand(&m1_m2, &mut auth_string)
            .map_err(|_| "HKDF auth expand failed")?;

        let hk_next = Hkdf::<Sha256>::new(Some(b"UKEY2 v1 next"), &dhs);
        let mut next_secret = [0u8; 32];
        hk_next
            .expand(&m1_m2, &mut next_secret)
            .map_err(|_| "HKDF next expand failed")?;

        let d2d_salt = Sha256::digest(b"D2D");
        let hk_d2d = Hkdf::<Sha256>::new(Some(&d2d_salt), &next_secret);
        let mut client_key = [0u8; 32];
        let mut server_key = [0u8; 32];
        hk_d2d
            .expand(b"client", &mut client_key)
            .map_err(|_| "HKDF client expand failed")?;
        hk_d2d
            .expand(b"server", &mut server_key)
            .map_err(|_| "HKDF server expand failed")?;

        let pin_code = D2DSession::pin_from_auth_string(&auth_string);
        Ok(D2DSession {
            encode_key: server_key,
            decode_key: client_key,
            encode_seq: 0,
            decode_seq: 0,
            pin_code,
            auth_string,
        })
    }
}

/// Bắt tay UKEY2 phía Client (phục vụ kiểm thử vòng lặp loopback Quick Share hoàn chỉnh).
#[cfg(test)]
pub fn client_ukey2_handshake_init() -> (EphemeralSecret, Vec<u8>, Vec<u8>) {
    let secret = EphemeralSecret::random(&mut OsRng);
    let pub_key = PublicKey::from(&secret);
    let generic_pk = encode_p256_generic_key(&pub_key).unwrap();
    let finish_inner = Ukey2ClientFinished {
        public_key: Some(generic_pk.encode_to_vec()),
    };
    let finish_raw = Ukey2Message {
        message_type: Some(ukey2_type::CLIENT_FINISH),
        message_data: Some(finish_inner.encode_to_vec()),
    }
    .encode_to_vec();

    let commitment = Sha512::digest(&finish_raw).to_vec();
    let mut random = [0u8; 32];
    OsRng.fill_bytes(&mut random);

    let init_inner = Ukey2ClientInit {
        version: Some(1),
        random: Some(random.to_vec()),
        cipher_commitments: vec![crate::quickshare::proto::CipherCommitment {
            handshake_cipher: Some(HANDSHAKE_CIPHER_P256_SHA512),
            commitment: Some(commitment),
        }],
        next_protocol: Some("AES_256_CBC-HMAC_SHA256".to_string()),
    };
    let init_raw = Ukey2Message {
        message_type: Some(ukey2_type::CLIENT_INIT),
        message_data: Some(init_inner.encode_to_vec()),
    }
    .encode_to_vec();
    (secret, init_raw, finish_raw)
}

#[cfg(test)]
pub fn client_ukey2_complete(
    secret: EphemeralSecret,
    client_init_raw: &[u8],
    server_init_raw: &[u8],
) -> Result<D2DSession, String> {
    let outer = Ukey2Message::decode(server_init_raw).map_err(|e| e.to_string())?;
    let server_init =
        Ukey2ServerInit::decode(outer.message_data.unwrap_or_default().as_slice())
            .map_err(|e| e.to_string())?;
    let generic_pk =
        GenericPublicKey::decode(server_init.public_key.unwrap_or_default().as_slice())
            .map_err(|e| e.to_string())?;
    let ec = generic_pk.ec_p256_public_key.ok_or("Missing server ec key")?;
    let server_pub = decode_p256_coords(&ec.x, &ec.y)?;

    let shared = secret.diffie_hellman(&server_pub);
    let dhs = Sha256::digest(shared.raw_secret_bytes());
    let mut m1_m2 = Vec::with_capacity(client_init_raw.len() + server_init_raw.len());
    m1_m2.extend_from_slice(client_init_raw);
    m1_m2.extend_from_slice(server_init_raw);

    let hk_auth = Hkdf::<Sha256>::new(Some(b"UKEY2 v1 auth"), &dhs);
    let mut auth_string = vec![0u8; 32];
    hk_auth.expand(&m1_m2, &mut auth_string).unwrap();

    let hk_next = Hkdf::<Sha256>::new(Some(b"UKEY2 v1 next"), &dhs);
    let mut next_secret = [0u8; 32];
    hk_next.expand(&m1_m2, &mut next_secret).unwrap();

    let d2d_salt = Sha256::digest(b"D2D");
    let hk_d2d = Hkdf::<Sha256>::new(Some(&d2d_salt), &next_secret);
    let mut client_key = [0u8; 32];
    let mut server_key = [0u8; 32];
    hk_d2d.expand(b"client", &mut client_key).unwrap();
    hk_d2d.expand(b"server", &mut server_key).unwrap();

    let pin_code = D2DSession::pin_from_auth_string(&auth_string);
    Ok(D2DSession {
        encode_key: client_key,
        decode_key: server_key,
        encode_seq: 0,
        decode_seq: 0,
        pin_code,
        auth_string,
    })
}

fn derive_message_keys(base_key: &[u8; 32]) -> ([u8; 32], [u8; 32]) {
    let salt = Sha256::digest(b"SecureMessage");
    let hk = Hkdf::<Sha256>::new(Some(&salt), base_key);
    let mut enc_key = [0u8; 32];
    let mut sig_key = [0u8; 32];
    let _ = hk.expand(b"ENC:2", &mut enc_key);
    let _ = hk.expand(b"SIG:1", &mut sig_key);
    (enc_key, sig_key)
}

fn encode_p256_generic_key(pub_key: &PublicKey) -> Result<GenericPublicKey, String> {
    let point = pub_key.to_encoded_point(false);
    let x_raw = point.x().ok_or_else(|| "Missing X coordinate".to_string())?;
    let y_raw = point.y().ok_or_else(|| "Missing Y coordinate".to_string())?;
    Ok(GenericPublicKey {
        r#type: Some(1), // EC_P256
        ec_p256_public_key: Some(EcP256PublicKey {
            x: to_twos_complement(x_raw),
            y: to_twos_complement(y_raw),
        }),
    })
}

/// Google SecureMessage chuẩn hóa tọa độ P-256 sang two's complement dương (thêm 0x00 đầu nếu bit cao = 1).
fn to_twos_complement(bytes: &[u8]) -> Vec<u8> {
    if bytes.first().map(|b| (b & 0x80) != 0).unwrap_or(false) {
        let mut out = Vec::with_capacity(bytes.len() + 1);
        out.push(0x00);
        out.extend_from_slice(bytes);
        out
    } else {
        bytes.to_vec()
    }
}

fn decode_p256_coords(x: &[u8], y: &[u8]) -> Result<PublicKey, String> {
    let mut sec1 = [0u8; 65];
    sec1[0] = 0x04;
    copy_coord(x, &mut sec1[1..33])?;
    copy_coord(y, &mut sec1[33..65])?;
    PublicKey::from_sec1_bytes(&sec1).map_err(|e| format!("Invalid P-256 key: {e}"))
}

fn copy_coord(src: &[u8], dst: &mut [u8]) -> Result<(), String> {
    let trimmed = if src.len() > 32 && src[0] == 0x00 {
        &src[src.len() - 32..]
    } else if src.len() <= 32 {
        src
    } else {
        return Err(format!("Coordinate too long: {}", src.len()));
    };
    let offset = 32 - trimmed.len();
    dst[offset..].copy_from_slice(trimmed);
    Ok(())
}
