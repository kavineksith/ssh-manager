# WARNING

- Private keys, tokens and `.pem` files are **secrets**. Never commit, paste or email them.
- Prefer passphrase-protected keys (`keygen -p`).
- Keep file permissions at `600` (files) and `700` (directories).
- Tokens printed to a terminal may end up in scrollback or shell history. Use `env add` instead.
- Rotate anything you suspect is exposed. Revoke leaked GitHub tokens immediately.
- Self-signed certificates are for testing; use a real CA in production.
- Review every script before running it.
