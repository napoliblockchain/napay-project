#!/usr/bin/env bash
# Shared literal S3 config and isolated client; caller owns scratch and cleanup.
offsite_load_s3_config() {
    offsite_private_path "$config" config
    local line field value
    declare -gA values=()
    [[ $(stat -c '%s' -- "$config") -le 16384 ]] || fail 'configuration is too large.'
    while IFS= read -r line || [[ -n $line ]]; do
        [[ -z $line || $line == \#* ]] && continue
        [[ $line != *$'\r'* && $line == *=* ]] || fail 'malformed configuration line.'
        field=${line%%=*}; value=${line#*=}
        case $field in
            S3_ENDPOINT|S3_BUCKET|S3_PREFIX|S3_REGION|S3_ACCESS_KEY_ID|S3_SECRET_ACCESS_KEY) ;;
            *) fail 'unsupported configuration field.' ;;
        esac
        [[ ! -v values[$field] && -n $value ]] || fail 'duplicate or empty configuration field.'
        values[$field]=$value
    done < "$config"
    for field in S3_ENDPOINT S3_BUCKET S3_PREFIX S3_REGION S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY; do
        [[ -v values[$field] ]] || fail 'required configuration field is missing.'
    done
    [[ ${values[S3_ENDPOINT]} =~ ^https://[a-z0-9][a-z0-9-]{0,62}\.contabostorage\.com$ ]] \
        || fail 'a Contabo HTTPS endpoint without path or credentials is required.'
    [[ ${values[S3_BUCKET]} =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] || fail 'invalid bucket name.'
    [[ ${values[S3_PREFIX]} =~ ^[a-zA-Z0-9][a-zA-Z0-9_/-]{0,119}$ && ${values[S3_PREFIX]} != */ \
        && ${values[S3_PREFIX]} != *//* ]] || fail 'invalid backup prefix.'
    [[ ${values[S3_REGION]} =~ ^[a-zA-Z0-9][a-zA-Z0-9-]{0,39}$ ]] || fail 'invalid S3 region.'
    for field in S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY; do
        value=${values[$field]}
        [[ $value =~ ^[A-Za-z0-9/+=_-]+$ && ${#value} -ge 8 && ${#value} -le 256 ]] \
            || fail 'invalid credential format.'
    done
}
offsite_prepare_s3_client() {
    command -v rclone >/dev/null || fail 'rclone is unavailable.'
    # Do not inherit credentials, proxies, debug options or backend overrides.
    client=(env -i PATH="$PATH" HOME="$scratch" TMPDIR="$scratch" LC_ALL=C rclone)
    {
        printf '[offsite]\ntype = s3\nprovider = Other\nenv_auth = false\n'
        printf 'endpoint = %s\nregion = %s\n' "${values[S3_ENDPOINT]}" "${values[S3_REGION]}"
        printf 'access_key_id = %s\nsecret_access_key = %s\n' "${values[S3_ACCESS_KEY_ID]}" "${values[S3_SECRET_ACCESS_KEY]}"
    } > "$scratch/rclone.conf"
}
