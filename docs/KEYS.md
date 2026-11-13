# SSH keys

Default type is ed25519. RSA keys should be at least 3072 bits (4096 default here).
Use `-p` to set a passphrase. `validate` checks permissions and passphrase state.
Add the `.pub` file to `~/.ssh/authorized_keys` or to GitHub.
