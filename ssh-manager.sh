#!/usr/bin/env bash
# =============================================================================
# ssh-manager.sh - SSH key, token, certificate and PEM management utility
# -----------------------------------------------------------------------------
# DESCRIPTION
#   One script to generate/validate OpenSSH keys, create random tokens of any
#   length, store them as environment variables, issue SSH certificates,
#   create X.509 self-signed certificates and convert/verify PEM files.
#
# REQUIRES  : bash >= 4, openssh-client (ssh-keygen), openssl, coreutils
# LICENSE   : MIT (see LICENSE)
# WARNING   : Handles secret material. Read WARNING.md and DISCLAIMER.md.
# USAGE     : ./ssh-manager.sh help
# =============================================================================

set -euo pipefail
umask 077   # every file we create is private by default

readonly VERSION="1.0.0"
readonly SCRIPT_NAME="$(basename "$0")"
readonly BASE_DIR="${SSHM_HOME:-$HOME/.ssh-manager}"
readonly KEY_DIR="${SSHM_KEY_DIR:-$BASE_DIR/keys}"
readonly CERT_DIR="${SSHM_CERT_DIR:-$BASE_DIR/certs}"
readonly ENV_FILE_DEFAULT="${SSHM_ENV_FILE:-$BASE_DIR/secrets.env}"

# ----------------------------------------------------------------------------
# Logging helpers
# ----------------------------------------------------------------------------
log()  { printf '[%s] %s\n' "INFO" "$*" >&2; }
warn() { printf '[%s] %s\n' "WARN" "$*" >&2; }
die()  { printf '[%s] %s\n' "ERROR" "$*" >&2; exit 1; }

# need_cmd <cmd>: abort if a required binary is missing.
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "Missing dependency: $1"; }

# init_dirs: create working directories with strict permissions.
init_dirs() {
  mkdir -p "$KEY_DIR" "$CERT_DIR"
  chmod 700 "$BASE_DIR" "$KEY_DIR" "$CERT_DIR"
}

# is_uint <value>: true when value is a non-negative integer.
is_uint() { [[ "${1:-}" =~ ^[0-9]+$ ]]; }

# ----------------------------------------------------------------------------
# Token generation
# ----------------------------------------------------------------------------
# gen_token <length> <encoding>
#   encoding: hex | base64 | urlsafe | alnum
#   Prints a cryptographically random token of exactly <length> characters.
gen_token() {
  local len="${1:-32}" enc="${2:-alnum}" raw
  is_uint "$len" && (( len >= 8 && len <= 4096 )) \
    || die "Token length must be an integer between 8 and 4096"
  case "$enc" in
    hex)     raw=$(openssl rand -hex $(( len / 2 + 1 ))) ;;
    base64)  raw=$(openssl rand -base64 $(( len * 2 )) | tr -d '\n') ;;
    urlsafe) raw=$(openssl rand -base64 $(( len * 2 )) | tr -d '\n=' | tr '+/' '-_') ;;
    alnum)   raw=$(openssl rand -base64 $(( len * 4 )) | tr -d '\n' | tr -dc 'A-Za-z0-9') ;;
    *) die "Unknown encoding '$enc' (use hex|base64|urlsafe|alnum)" ;;
  esac
  printf '%s\n' "${raw:0:len}"
}

cmd_token() {
  local len=32 enc=alnum count=1
  while getopts "l:e:n:" o; do
    case $o in l) len=$OPTARG ;; e) enc=$OPTARG ;; n) count=$OPTARG ;; *) die "bad option" ;; esac
  done
  is_uint "$count" && (( count >= 1 && count <= 1000 )) || die "-n must be 1..1000"
  local i; for (( i = 0; i < count; i++ )); do gen_token "$len" "$enc"; done
}

# ----------------------------------------------------------------------------
# Environment variable store
# ----------------------------------------------------------------------------
# valid_name <NAME>: shell-safe variable name check.
valid_name() { [[ "${1:-}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "Invalid variable name: ${1:-}"; }

# env_set <file> <NAME> <value>: add or replace NAME in the env file.
env_set() {
  local file="$1" name="$2" value="$3" tmp
  valid_name "$name"
  touch "$file"; chmod 600 "$file"
  tmp="$(mktemp)"
  grep -v "^export ${name}=" "$file" > "$tmp" || true
  printf "export %s='%s'\n" "$name" "$value" >> "$tmp"
  mv "$tmp" "$file"; chmod 600 "$file"
}

cmd_env() {
  local sub="${1:-}"; shift || true
  local file="$ENV_FILE_DEFAULT" name="" len=32 enc=alnum
  while getopts "f:k:l:e:" o; do
    case $o in f) file=$OPTARG ;; k) name=$OPTARG ;; l) len=$OPTARG ;; e) enc=$OPTARG ;; *) die "bad option" ;; esac
  done
  init_dirs
  case "$sub" in
    add)    [[ -n "$name" ]] || die "-k NAME required"
            env_set "$file" "$name" "$(gen_token "$len" "$enc")"
            log "Stored $name (length $len, $enc) in $file"
            log "Load it with: source $file" ;;
    list)   [[ -f "$file" ]] || die "No env file at $file"
            sed -E "s/^(export [A-Za-z_0-9]+=).*/\1'********'/" "$file" ;;
    remove) [[ -n "$name" ]] || die "-k NAME required"
            [[ -f "$file" ]] || die "No env file at $file"
            grep -v "^export ${name}=" "$file" > "$file.tmp" || true
            mv "$file.tmp" "$file"; chmod 600 "$file"; log "Removed $name" ;;
    *) die "Usage: $SCRIPT_NAME env {add|list|remove} [-f file] [-k NAME] [-l len] [-e enc]" ;;
  esac
}

# ----------------------------------------------------------------------------
# OpenSSH keys
# ----------------------------------------------------------------------------
cmd_keygen() {
  local type=ed25519 bits="" name="" comment="${USER:-user}@$(hostname)" dir="$KEY_DIR" ask=0
  while getopts "t:b:n:c:d:p" o; do
    case $o in t) type=$OPTARG ;; b) bits=$OPTARG ;; n) name=$OPTARG ;; c) comment=$OPTARG ;;
               d) dir=$OPTARG ;; p) ask=1 ;; *) die "bad option" ;; esac
  done
  need_cmd ssh-keygen; init_dirs; mkdir -p "$dir"
  [[ -n "$name" ]] || name="id_${type}_$(date +%Y%m%d_%H%M%S)"
  local out="$dir/$name" args=(-t "$type" -C "$comment" -f "$out")
  case "$type" in
    rsa)     args+=(-b "${bits:-4096}"); is_uint "${bits:-4096}" && (( ${bits:-4096} >= 3072 )) \
               || warn "RSA keys below 3072 bits are considered weak" ;;
    ecdsa)   args+=(-b "${bits:-521}") ;;
    ed25519) ;;
    *) die "Unsupported key type '$type' (rsa|ecdsa|ed25519)" ;;
  esac
  [[ -e "$out" ]] && die "Refusing to overwrite $out"
  if (( ask )); then ssh-keygen "${args[@]}"          # prompts for passphrase
  else warn "No passphrase set. Use -p to be prompted."; ssh-keygen -q "${args[@]}" -N ""
  fi
  chmod 600 "$out"; chmod 644 "$out.pub"
  log "Created $out and $out.pub"
  ssh-keygen -lf "$out.pub" >&2
}

cmd_validate() {
  local f="${1:-}"; [[ -n "$f" ]] || die "Usage: $SCRIPT_NAME validate <key-file>"
  [[ -f "$f" ]] || die "File not found: $f"
  need_cmd ssh-keygen
  if grep -q "PRIVATE KEY" "$f"; then
    local mode; mode=$(stat -c '%a' "$f" 2>/dev/null || stat -f '%Lp' "$f")
    [[ "$mode" == "600" || "$mode" == "400" ]] && log "Permissions OK ($mode)" \
      || warn "Permissions are $mode; run: chmod 600 $f"
    if ssh-keygen -y -P "" -f "$f" >/dev/null 2>&1; then
      warn "Key is valid but has NO passphrase"
    else
      log "Key is passphrase protected or unreadable (cannot check without passphrase)"
    fi
    ssh-keygen -lf "$f" 2>/dev/null || true
  elif ssh-keygen -lf "$f" >/dev/null 2>&1; then
    log "Valid public key:"; ssh-keygen -lf "$f"
  else
    die "Not a valid OpenSSH key: $f"
  fi
}

cmd_fingerprint() {
  local f="${1:-}"; [[ -f "$f" ]] || die "Usage: $SCRIPT_NAME fingerprint <key-file>"
  ssh-keygen -lf "$f" -E sha256; ssh-keygen -lf "$f" -E md5
}

cmd_list() {
  init_dirs; log "Keys in $KEY_DIR"
  local f; for f in "$KEY_DIR"/*.pub; do [[ -e "$f" ]] && ssh-keygen -lf "$f"; done || true
  log "Certs in $CERT_DIR"; ls -1 "$CERT_DIR" 2>/dev/null || true
}

# ----------------------------------------------------------------------------
# SSH certificates (OpenSSH CA)
# ----------------------------------------------------------------------------
cmd_ca() {   # ca <name>  -> creates a CA key pair
  local name="${1:-ssh_ca}"; need_cmd ssh-keygen; init_dirs
  [[ -e "$KEY_DIR/$name" ]] && die "CA already exists: $KEY_DIR/$name"
  ssh-keygen -t ed25519 -C "ssh-ca-$name" -f "$KEY_DIR/$name"
  log "CA created: $KEY_DIR/$name"
}

cmd_sign() {  # sign <ca-key> <pubkey> <identity> <principals> [validity]
  local ca="${1:-}" pub="${2:-}" id="${3:-}" princ="${4:-}" valid="${5:-+52w}"
  [[ -f "$ca" && -f "$pub" && -n "$id" && -n "$princ" ]] \
    || die "Usage: $SCRIPT_NAME sign <ca-key> <user.pub> <identity> <principals,csv> [validity e.g. +30d]"
  need_cmd ssh-keygen
  ssh-keygen -s "$ca" -I "$id" -n "$princ" -V "$valid" "$pub"
  log "Certificate written: ${pub%.pub}-cert.pub"
  ssh-keygen -Lf "${pub%.pub}-cert.pub"
}

cmd_certinfo() { [[ -f "${1:-}" ]] || die "Usage: $SCRIPT_NAME certinfo <cert.pub>"; ssh-keygen -Lf "$1"; }

# ----------------------------------------------------------------------------
# X.509 certificates and PEM files
# ----------------------------------------------------------------------------
cmd_selfsigned() {  # selfsigned <CN> [days] [rsa-bits]
  local cn="${1:-}" days="${2:-365}" bits="${3:-4096}"
  [[ -n "$cn" ]] || die "Usage: $SCRIPT_NAME selfsigned <common-name> [days] [bits]"
  need_cmd openssl; init_dirs
  local base="$CERT_DIR/${cn//[^A-Za-z0-9._-]/_}"
  openssl req -x509 -newkey "rsa:$bits" -sha256 -days "$days" -nodes \
    -keyout "$base.key.pem" -out "$base.crt.pem" -subj "/CN=$cn" \
    -addext "subjectAltName=DNS:$cn" 2>/dev/null
  chmod 600 "$base.key.pem"
  log "Created $base.key.pem and $base.crt.pem"
}

cmd_pem() {
  local sub="${1:-}"; shift || true
  need_cmd openssl
  case "$sub" in
    convert)  # convert OpenSSH private key to PEM (in place on a copy)
      local f="${1:-}"; [[ -f "$f" ]] || die "Usage: $SCRIPT_NAME pem convert <ssh-private-key>"
      cp "$f" "$f.pem"; chmod 600 "$f.pem"
      ssh-keygen -p -m PEM -f "$f.pem" -N "" -P "" >/dev/null 2>&1 \
        || ssh-keygen -p -m PEM -f "$f.pem"
      log "PEM written: $f.pem" ;;
    pubpem)   # export SSH public key as PKCS8 PEM
      local f="${1:-}"; [[ -f "$f" ]] || die "Usage: $SCRIPT_NAME pem pubpem <key.pub>"
      ssh-keygen -e -m PKCS8 -f "$f" ;;
    genrsa)   # genrsa <name> [bits]
      local n="${1:-}" b="${2:-4096}"; [[ -n "$n" ]] || die "Usage: $SCRIPT_NAME pem genrsa <name> [bits]"
      init_dirs; openssl genpkey -algorithm RSA -pkeyopt "rsa_keygen_bits:$b" -out "$CERT_DIR/$n.pem"
      chmod 600 "$CERT_DIR/$n.pem"; log "Created $CERT_DIR/$n.pem" ;;
    verify)
      local f="${1:-}"; [[ -f "$f" ]] || die "Usage: $SCRIPT_NAME pem verify <file.pem>"
      if grep -q "BEGIN CERTIFICATE" "$f"; then
        openssl x509 -in "$f" -noout -subject -issuer -dates -fingerprint -sha256
        openssl x509 -in "$f" -noout -checkend 0 >/dev/null && log "Certificate not expired" \
          || warn "Certificate is EXPIRED"
      elif grep -q "PRIVATE KEY" "$f"; then
        openssl pkey -in "$f" -noout -check 2>/dev/null && log "Private key is consistent" \
          || die "Private key invalid or encrypted"
      elif grep -q "PUBLIC KEY" "$f"; then
        openssl pkey -pubin -in "$f" -noout && log "Public key valid"
      else die "Unrecognised PEM content"; fi ;;
    *) die "Usage: $SCRIPT_NAME pem {convert|pubpem|genrsa|verify} ..." ;;
  esac
}

# ----------------------------------------------------------------------------
# Help / dispatcher
# ----------------------------------------------------------------------------
usage() {
cat <<EOF
$SCRIPT_NAME v$VERSION - SSH management utility (OpenSSH + OpenSSL)

  keygen [-t ed25519|rsa|ecdsa] [-b bits] [-n name] [-c comment] [-d dir] [-p]
  validate <key-file>            Validate key, permissions, passphrase state
  fingerprint <key-file>         SHA256 and MD5 fingerprints
  list                           List managed keys and certs
  token [-l len] [-e hex|base64|urlsafe|alnum] [-n count]
  env add|list|remove [-f file] [-k NAME] [-l len] [-e enc]
  ca [name]                      Create an SSH certificate authority key
  sign <ca> <pub> <id> <principals> [validity]
  certinfo <cert.pub>            Inspect an SSH certificate
  selfsigned <CN> [days] [bits]  X.509 self-signed cert + key (PEM)
  pem convert|pubpem|genrsa|verify ...
  help | version

Data directory: $BASE_DIR   (override with SSHM_HOME)
WARNING: you are handling secrets. Read WARNING.md and DISCLAIMER.md.
EOF
}

main() {
  local cmd="${1:-help}"; shift || true
  case "$cmd" in
    keygen) cmd_keygen "$@" ;;      validate) cmd_validate "$@" ;;
    fingerprint) cmd_fingerprint "$@" ;; list) cmd_list ;;
    token) need_cmd openssl; cmd_token "$@" ;;
    env) need_cmd openssl; cmd_env "$@" ;;
    ca) cmd_ca "$@" ;;              sign) cmd_sign "$@" ;;
    certinfo) cmd_certinfo "$@" ;;  selfsigned) cmd_selfsigned "$@" ;;
    pem) cmd_pem "$@" ;;
    version|-v|--version) echo "$VERSION" ;;
    help|-h|--help) usage ;;
    *) usage; die "Unknown command: $cmd" ;;
  esac
}

main "$@"
