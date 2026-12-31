//! Test the production TLS defaults and a positive control on the same socket.
//! No public network, long-lived private key or user-facing insecure mode.
use super::*;
use rustls::{ServerConfig, ServerConnection, StreamOwned, pki_types::PrivatePkcs8KeyDer};
use std::{
    io::{Read, Write},
    net::TcpListener,
    sync::Arc,
    thread,
};
use ureq::tls::{Certificate, RootCerts};

#[test]
fn https_requires_a_trusted_certificate() {
    let key = rcgen::generate_simple_self_signed(vec!["127.0.0.1".into()]).unwrap();
    let cert = key.cert.der().clone();
    let server = Arc::new(
        ServerConfig::builder_with_provider(
            Arc::new(rustls::crypto::aws_lc_rs::default_provider()),
        )
        .with_safe_default_protocol_versions()
        .unwrap()
        .with_no_client_auth()
        .with_single_cert(
            vec![cert.clone()],
            PrivatePkcs8KeyDer::from(key.signing_key.serialize_der()).into(),
        )
        .unwrap(),
    );
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let origin = format!("https://{}", listener.local_addr().unwrap());
    let worker = thread::spawn(move || {
        for trusted in [false, true] {
            let (socket, _) = listener.accept().unwrap();
            socket
                .set_read_timeout(Some(Duration::from_secs(5)))
                .unwrap();
            let mut stream =
                StreamOwned::new(ServerConnection::new(server.clone()).unwrap(), socket);
            let mut request = [0; 1024];
            let result = stream.read(&mut request);
            if trusted {
                assert!(result.unwrap() > 0);
                stream
                    .write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok")
                    .unwrap();
                stream.flush().unwrap();
            } else {
                assert!(result.is_err() || result.unwrap() == 0);
            }
        }
    });
    let mut ctx = Context::new().unwrap();
    ctx.grant("--allow-net", &origin).unwrap();
    let options = Options::default();
    let error = send(
        &ctx,
        &format!("{origin}/?token=private"),
        &options,
        TlsConfig::default(),
    )
    .unwrap_err();
    assert_eq!(error.code, "HTTP_IO");
    assert!(!error.message.contains("private"));

    // Trust only this ephemeral fixture certificate, still checking its name.
    let roots = RootCerts::new_with_certs(&[Certificate::from_der(&cert).to_owned()]);
    let tls = TlsConfig::builder().root_certs(roots).build();
    let response = send(&ctx, &origin, &options, tls).unwrap();
    assert_eq!(capture(response, &options).unwrap(), b"ok");
    worker.join().unwrap();
}
