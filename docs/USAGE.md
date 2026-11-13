# How to use ssh-manager.sh

```bash
./ssh-manager.sh keygen -t ed25519 -n work -p      # key with passphrase prompt
./ssh-manager.sh keygen -t rsa -b 4096 -n legacy
./ssh-manager.sh validate ~/.ssh-manager/keys/work
./ssh-manager.sh fingerprint ~/.ssh-manager/keys/work.pub
./ssh-manager.sh token -l 64 -e urlsafe -n 3
./ssh-manager.sh env add -k DB_PASSWORD -l 40
./ssh-manager.sh env list
./ssh-manager.sh ca myca
./ssh-manager.sh sign ~/.ssh-manager/keys/myca ~/.ssh-manager/keys/work.pub alice alice +30d
./ssh-manager.sh selfsigned dev.local 365
./ssh-manager.sh pem verify ~/.ssh-manager/certs/dev.local.crt.pem
```

Set `SSHM_HOME` to change the data directory.
