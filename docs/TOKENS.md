# Tokens

`token -l <8..4096> -e <hex|base64|urlsafe|alnum> -n <count>` uses `openssl rand`
(a CSPRNG). Prefer length 32 or more for secrets. Do not reuse tokens across services.
