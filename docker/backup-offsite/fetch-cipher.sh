#!/usr/bin/env bash
# Shared bounded ciphertext transfer; callers validate config, paths and selection.
offsite_fetch_cipher() {
    local name=$1 digest=$2 maximum=$3 duration=$4 budget
    [[ $name =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,179}\.gpg$ \
        && $digest =~ ^[a-f0-9]{64}$ \
        && $maximum =~ ^[1-9][0-9]{0,11}$ ]] || fail 'invalid ciphertext transfer parameters.'
    [[ $maximum -le 107374182400 ]] || fail 'ciphertext transfer limit exceeds 100 GiB.'
    [[ $duration == 1m || $duration == 30m ]] || fail 'invalid transfer duration.'
    budget=$((maximum + 1))
    scratch=$(mktemp -d)
    staging=''
    cleanup() {
        rm -rf -- "$scratch"
        [[ -z $staging ]] || rm -rf -- "$staging"
        return 0
    }
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    offsite_prepare_s3_client
    staging=$(mktemp -d "$output/.fetch.XXXXXXXX")
    partial="$staging/$name"
    remote="offsite:${values[S3_BUCKET]}/${values[S3_PREFIX]}/$digest-$name"
    options=(--config "$scratch/rclone.conf" --count "$budget" --max-transfer "$budget" --cutoff-mode hard \
        --max-depth 1 --retries 1 --low-level-retries 1 --contimeout 5s --timeout 30s \
        --max-duration "$duration" --transfers 1 --checkers 1 --multi-thread-streams 0 \
        --s3-no-check-bucket --stats 0 --log-level ERROR)
    [[ -z $ca ]] || options+=(--ca-cert "$ca")
    "${client[@]}" cat "$remote" "${options[@]}" > "$partial" 2>/dev/null \
        || fail 'transfer failed; no ciphertext published.'
    [[ -s $partial && $(stat -c '%s' -- "$partial") -le $maximum ]] || fail 'ciphertext size is invalid.'
    [[ $(sha256sum -- "$partial" | cut -d' ' -f1) == "$digest" ]] || fail 'ciphertext checksum mismatch.'
    bash "$tools/upload.sh" --check "$config" "$partial" ${ca:+"$ca"} >/dev/null 2>&1 \
        || fail 'download is not a valid encrypted envelope.'
    ln -T -- "$partial" "$target" 2>/dev/null || fail 'destination cannot be published without replacement.'
}
