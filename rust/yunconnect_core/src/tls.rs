use rustls::client::danger::{HandshakeSignatureValid, ServerCertVerified, ServerCertVerifier};
use rustls::pki_types::{CertificateDer, PrivateKeyDer, ServerName, UnixTime};
use rustls::{ClientConfig, DigitallySignedStruct, Error as RustlsError, ServerConfig, SignatureScheme};
use sha2::{Digest, Sha256};
use std::io::BufReader;
use std::sync::Arc;

/// Tiện ích nạp cặp chứng chỉ/khóa PEM cho TLS 1.2/1.3 (dùng `ring`, tương thích 100% Android/macOS/Windows).
pub fn build_server_config(cert_pem: &str, key_pem: &str) -> Result<Arc<ServerConfig>, String> {
    ensure_crypto_provider();
    let mut cert_reader = BufReader::new(cert_pem.as_bytes());
    let certs: Vec<CertificateDer<'static>> = rustls_pemfile::certs(&mut cert_reader)
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("Invalid certificate PEM: {e}"))?;
    if certs.is_empty() {
        return Err("No certificates found in cert_pem".to_string());
    }

    let mut key_reader = BufReader::new(key_pem.as_bytes());
    let key: PrivateKeyDer<'static> = rustls_pemfile::private_key(&mut key_reader)
        .map_err(|e| format!("Invalid private key PEM: {e}"))?
        .ok_or_else(|| "No private key found in key_pem".to_string())?;

    let mut cfg = ServerConfig::builder()
        .with_no_client_auth()
        .with_single_cert(certs, key)
        .map_err(|e| format!("Failed to build rustls ServerConfig: {e}"))?;
    cfg.alpn_protocols = vec![b"http/1.1".to_vec()];
    Ok(Arc::new(cfg))
}

/// Tạo TLS client chỉ tin cậy đúng chứng chỉ tự ký khớp `expected_fingerprint` (SHA-256 hex 64 ký tự).
pub fn build_pinned_client_config(expected_fingerprint: &str) -> Arc<ClientConfig> {
    ensure_crypto_provider();
    let verifier = Arc::new(FingerprintCertVerifier {
        expected_hex: expected_fingerprint.trim().to_ascii_lowercase(),
    });
    let mut cfg = ClientConfig::builder()
        .dangerous()
        .with_custom_certificate_verifier(verifier)
        .with_no_client_auth();
    cfg.alpn_protocols = vec![b"http/1.1".to_vec()];
    Arc::new(cfg)
}

pub fn fingerprint_from_der(der: &[u8]) -> String {
    let digest = Sha256::digest(der);
    let mut out = String::with_capacity(64);
    for byte in digest {
        out.push_str(&format!("{:02x}", byte));
    }
    out
}

pub fn ensure_crypto_provider() {
    let _ = rustls::crypto::ring::default_provider().install_default();
}

#[derive(Debug)]
struct FingerprintCertVerifier {
    expected_hex: String,
}

impl ServerCertVerifier for FingerprintCertVerifier {
    fn verify_server_cert(
        &self,
        end_entity: &CertificateDer<'_>,
        _intermediates: &[CertificateDer<'_>],
        _server_name: &ServerName<'_>,
        _ocsp_response: &[u8],
        _now: UnixTime,
    ) -> Result<ServerCertVerified, RustlsError> {
        let actual = fingerprint_from_der(end_entity.as_ref());
        if actual == self.expected_hex {
            Ok(ServerCertVerified::assertion())
        } else {
            Err(RustlsError::General(format!(
                "fingerprint_mismatch:{}:{}",
                self.expected_hex, actual
            )))
        }
    }

    fn verify_tls12_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer<'_>,
        dss: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, RustlsError> {
        rustls::crypto::verify_tls12_signature(
            message,
            cert,
            dss,
            &rustls::crypto::ring::default_provider().signature_verification_algorithms,
        )
    }

    fn verify_tls13_signature(
        &self,
        message: &[u8],
        cert: &CertificateDer<'_>,
        dss: &DigitallySignedStruct,
    ) -> Result<HandshakeSignatureValid, RustlsError> {
        rustls::crypto::verify_tls13_signature(
            message,
            cert,
            dss,
            &rustls::crypto::ring::default_provider().signature_verification_algorithms,
        )
    }

    fn supported_verify_schemes(&self) -> Vec<SignatureScheme> {
        rustls::crypto::ring::default_provider()
            .signature_verification_algorithms
            .supported_schemes()
    }
}

/// Tạo TCP socket hiệu năng cao: `TCP_NODELAY` + buffer 4 MB (tránh nghẽn trên Wi-Fi 6 / Gigabit).
pub fn tune_tcp_stream(stream: &std::net::TcpStream) {
    let sock = socket2::SockRef::from(stream);
    let _ = sock.set_nodelay(true);
    let _ = sock.set_send_buffer_size(4 * 1024 * 1024);
    let _ = sock.set_recv_buffer_size(4 * 1024 * 1024);
}
