# Lab PKI: issue certificates without copying private keys

Use this only for a local lab you control. Complete the device preflight in the [reproduction guide](REPRODUCE.md). Before provisioning, make sure server, signer and client clocks agree. Use a physically offline signer or an isolated signer with no uplink; keep an encrypted recovery copy on independent media. Do not put the CA key or the passphrase on A9.

## 1. Generate leaf keys locally

Inside Debian on the phone, in the root-only `/etc/a9/pki` directory, use `umask 077`. Generate a new key and request only when the destination filenames do not already exist:

```bash
umask 077
openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
  -subj '/CN=A9 lab server' -keyout a9-server.key -out server.csr
```

In a fresh private staging directory on the workstation, generate its own client key and request:

```bash
umask 077
openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
  -subj '/CN=A9 lab notebook' -keyout a9-notebook.key -out client.csr
```

The leaf keys above are local plaintext files protected by permissions; use encrypted storage where appropriate. The unattended server needs to be able to read its own key. Copy **only the CSRs** to the signer, where they will be named `server.csr` and `client.csr`. Verify which machine produced each request before signing it.

## 2. Sign in a private offline workspace

For a new lab CA, use a fresh directory on separate storage. OpenSSL prompts for the CA passphrase; never add it to a command or config file. Do not run the CA-creation commands over an existing signer:

```bash
umask 077
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
  -aes-256-cbc -out a9-ca.key
openssl req -new -x509 -key a9-ca.key -days 1095 -subj '/CN=A9 lab root' \
  -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
  -addext 'keyUsage=critical,keyCertSign,cRLSign' -out a9-ca.crt
openssl req -in server.csr -noout -verify
openssl req -in client.csr -noout -verify
printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
  'extendedKeyUsage=serverAuth' 'subjectAltName=IP:192.168.43.1' > server.ext
printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
  'extendedKeyUsage=clientAuth' > client.ext
openssl x509 -req -in server.csr -CA a9-ca.crt -CAkey a9-ca.key \
  -CAcreateserial -days 90 -extfile server.ext -out a9-server.crt
openssl x509 -req -in client.csr -CA a9-ca.crt -CAkey a9-ca.key \
  -CAserial a9-ca.srl -days 90 -extfile client.ext -out a9-notebook.crt
openssl verify -CAfile a9-ca.crt -purpose sslserver -verify_ip 192.168.43.1 a9-server.crt
openssl verify -CAfile a9-ca.crt -purpose sslclient a9-notebook.crt
openssl x509 -in a9-ca.crt -noout -fingerprint -sha256
```

Keep signing and serial updates on one signer; save its issuance state and CA fingerprint. For a local hostname, explicitly add a DNS SAN to the server profile and supply your own verified name resolution; the IP SAN alone does not authorize a name. Only distribute public `.crt` files. On each endpoint compare the public key derived from the local key with the certificate's public key before installation. Verify the CA fingerprint through a trusted channel.

## 3. Validate without weakening policy

Install files at the paths in the [reproduction guide](REPRODUCE.md). Verify nginx config in the correct mount namespace, then confirm successful HTTPS with the expected certificate and rejection without a client certificate on a separate connection. Never disable cert validation to mask a clock or SAN failure. Keep USB recovery and old, still-trusted configuration available during a planned rotation, and test your rollback before retiring the old CA. If a CA key is compromised, do not restore trust in it.
