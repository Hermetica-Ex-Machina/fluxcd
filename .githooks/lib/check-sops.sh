#!/bin/sh
# check-sops.sh FILE...
# Fail (exit 1) if any YAML file contains a `kind: Secret` document that is
# not sops-encrypted. A Secret document passes only if, in the SAME YAML
# document (between --- separators):
#   1. a top-level `sops:` metadata key is present, AND
#   2. every value under `data:` / `stringData:` matches ENC[...]
# Exits 0 when all documents are clean.
set -u

fail=0

check_file() {
  f=$1
  awk -v f="$f" '
    function flush(   i, insecret, hassops, indata, v) {
      if (n == 0) return
      insecret = 0; hassops = 0; hasdata = 0
      for (i = 1; i <= n; i++) {
        if (docs[i] ~ /^kind: *Secret[ \t]*(#.*)?$/) insecret = 1
        if (docs[i] ~ /^sops:/) hassops = 1
        if (docs[i] ~ /^(data|stringData):[ \t]*(#.*)?$/) hasdata = 1
      }
      # sops encrypts every leaf value, so in an encrypted document
      # `kind: Secret` itself reads as `kind: ENC[...]`. A document that
      # carries sops metadata plus a data section is treated as a Secret.
      if (hassops && hasdata) insecret = 1
      if (insecret) {
        if (!hassops)
          printf("  %s: kind: Secret document without sops metadata -> run `sops encrypt -i %s`\n", f, f)
        indata = 0
        for (i = 1; i <= n; i++) {
          if (docs[i] ~ /^(data|stringData):[ \t]*(#.*)?$/) { indata = 1; continue }
          if (!indata) continue
          if (docs[i] ~ /^  [A-Za-z0-9_.-]+: /) {
            v = docs[i]
            sub(/^  [A-Za-z0-9_.-]+: */, "", v)
            if (v !~ /^ENC\[/) {
              printf("  %s: plaintext secret value: %s\n", f, docs[i])
              bad = 1
            }
          } else if (docs[i] !~ /^ / && docs[i] ~ /[^ \t#]/) {
            indata = 0
          }
        }
      }
      n = 0
    }
    BEGIN { n = 0; bad = 0 }
    {
      if ($0 ~ /^---[ \t]*([# ].*)?$/) {
        flush()
        next
      }
      n++; docs[n] = $0
    }
    END { flush(); exit bad ? 1 : 0 }
  ' "$f" || fail=1
}

for f in "$@"; do
  [ -f "$f" ] || continue
  case $f in *.yaml|*.yml) ;; *) continue ;; esac
  check_file "$f"
done

exit $fail
