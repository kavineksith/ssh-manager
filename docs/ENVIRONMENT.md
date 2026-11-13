# Environment variables

`env add -k NAME -l LEN` stores `export NAME='token'` in `~/.ssh-manager/secrets.env`
(mode 600). Load with `source ~/.ssh-manager/secrets.env`. `env list` masks values.
Do not commit this file; `.gitignore` excludes it.
