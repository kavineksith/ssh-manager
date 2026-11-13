# ssh-manager

A single-file Bash utility for managing OpenSSH keys, random tokens,
environment-variable secrets, SSH certificates, X.509 certificates and PEM files.

> **WARNING:** this tool creates secret material. See WARNING.md and DISCLAIMER.md.

## Features
- Generate/validate ed25519, RSA and ECDSA keys
- Random tokens of any length (hex, base64, urlsafe, alnum)
- Store tokens as `export NAME='...'` in a chmod 600 env file
- SSH certificate authority and signing
- Self-signed X.509 certificates, PEM conversion and verification

## Quick start
```bash
chmod +x ssh-manager.sh
./ssh-manager.sh keygen -t ed25519 -p
./ssh-manager.sh token -l 48 -e urlsafe
./ssh-manager.sh env add -k API_TOKEN -l 64
source ~/.ssh-manager/secrets.env
./ssh-manager.sh validate ~/.ssh-manager/keys/<name>
./ssh-manager.sh selfsigned example.local 365
./ssh-manager.sh help
```

## Documentation
See docs/ for usage, keys, certificates, tokens and environment handling.

## License
MIT - see LICENSE.
