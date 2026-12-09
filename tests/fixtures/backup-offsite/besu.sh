#!/usr/bin/env bash
# Cold physical recovery drill; never connects to existing Besu networks/data.
source "$root/tests/fixtures/backup-offsite/recovery.sh"
besu_source=''; besu_target=''; besu_network=''
besu_counter=0
besu_restore_cleanup() {
    local ids
    ids=$(docker ps -aq --filter "label=napay.backup-besu-drill=$run")
    [[ -z $ids ]] || docker rm -f $ids >/dev/null 2>&1 || true
    if [[ -n $besu_network && $(docker network inspect --format '{{index .Labels "napay.backup-besu-drill"}}' "$besu_network" 2>/dev/null || true) == "$run" ]]; then
        docker network rm "$besu_network" >/dev/null 2>&1 || true
    fi
}
besu_tools() {
    besu_counter=$((besu_counter + 1))
    timeout 240 docker run --rm --pull=never --name "$run-chain-tool-$besu_counter" \
        --label "napay.backup-besu-drill=$run" --user "$(id -u):$(id -g)" \
        --read-only --cap-drop ALL --security-opt no-new-privileges --memory 384m --cpus 1 --pids-limit 64 \
        --tmpfs /tmp:rw,noexec,nosuid,nodev,size=32m "$@"
}
besu_prepare_native() {
    mkdir "$work/besu-native"
    # Extract trusted image code once; mount it read-only instead of enabling /tmp execution.
    docker run --rm --pull=never --name "$run-native-code" --label "napay.backup-besu-drill=$run" \
        --network none --read-only --cap-drop ALL --security-opt no-new-privileges \
        --user "$(id -u):$(id -g)" --memory 256m --cpus 1 --pids-limit 64 \
        --tmpfs /tmp:rw,noexec,nosuid,nodev,size=16m -v "$work/besu-native:/native" \
        -w /native --entrypoint sh "$besu_image_id" -c '
        set -eu
        case $(uname -m) in
          x86_64) jna_entry=com/sun/jna/linux-x86-64/libjnidispatch.so; rocks_entry=librocksdbjni-linux64.so ;;
          aarch64) jna_entry=com/sun/jna/linux-aarch64/libjnidispatch.so; rocks_entry=librocksdbjni-linux-aarch64.so ;;
          *) exit 1 ;;
        esac
        set -- /opt/besu/lib/jna-[0-9]*.jar; test "$#" = 1
        jar xf "$1" "$jna_entry"
        cp "$jna_entry" libjnidispatch.so
        set -- /opt/besu/lib/rocksdbjni-[0-9]*.jar; test "$#" = 1
        jar xf "$1" "$rocks_entry"
        ln -s "$rocks_entry" librocksdbjni.so
        chmod 444 libjnidispatch.so "$rocks_entry"
        ' > "$work/besu-native.log" 2>&1 || fail 'cannot prepare trusted native image code'
}
besu_start() {
    local container=$1 data=$2 alias=$3
    docker run -d --pull=never --name "$container" --label "napay.backup-besu-drill=$run" \
        --user "$(id -u):$(id -g)" --read-only --cap-drop ALL --security-opt no-new-privileges \
        --memory 768m --cpus 1 --pids-limit 128 --network "$besu_network" --network-alias "$alias" \
        --tmpfs /tmp:rw,noexec,nosuid,nodev,size=64m -e "BESU_OPTS=-Xmx384m -Djna.boot.library.path=/opt/drill-native -Djna.nounpack=true -Djava.library.path=/opt/drill-native" -v "$work/besu-native:/opt/drill-native:ro" -v "$data:/data" "$besu_image_id" \
        --data-path=/data/db --genesis-file=/data/genesis.json --node-private-key-file=/data/key \
        --rpc-http-enabled --rpc-http-host=0.0.0.0 --rpc-http-api=ETH,NET,WEB3 --host-allowlist="$alias" \
        --min-gas-price=0 --discovery-enabled=false --sync-mode=FULL --sync-min-peers=0 >/dev/null
}
besu_wait() {
    local container=$1 alias=$2
    [[ $(docker inspect --format '{{.HostConfig.PortBindings | len}}' "$container") == 0 ]] || fail 'Besu fixture publishes host ports'
    besu_tools --network "$besu_network" -e CHAIN_RPC_URL="http://$alias:8545" "$besu_tools_image_id" \
        node --input-type=module -e '
        const url = process.env.CHAIN_RPC_URL;
        let ready = false;
        for (let attempt=0; attempt<90; attempt++) {
          try {
            const r = await fetch(url, {method:"POST", headers:{"Content-Type":"application/json"},
              body:JSON.stringify({jsonrpc:"2.0",id:1,method:"eth_blockNumber",params:[]}), signal:AbortSignal.timeout(3000)});
            if (r.ok && BigInt((await r.json()).result)>0n) { ready=true; break; }
          } catch {}
          await new Promise(resolve=>setTimeout(resolve,1000));
        }
        if (!ready) process.exit(1);' > "$work/besu-wait.log" 2>&1 || fail 'synthetic Besu did not start producing blocks'
}
besu_cold_backup() {
    [[ $(docker inspect --format '{{.State.Running}}' "$besu_source") == false ]] || return 1
    [[ ! -e $work/chain.tar.gz && ! -L $work/chain.tar.gz ]] || return 1
    tar --numeric-owner -C "$work/besu-source" -czf "$work/chain.tar.gz.partial" .
    gzip -t "$work/chain.tar.gz.partial"
    mv "$work/chain.tar.gz.partial" "$work/chain.tar.gz"
}
besu_extract() {
    local archive=$1 destination=$2 entry
    [[ -d $destination && ! -L $destination && -z $(find "$destination" -mindepth 1 -maxdepth 1 -print -quit) ]] || return 1
    tar -tzf "$archive" > "$work/besu-archive-list" 2>/dev/null || return 1
    [[ -s $work/besu-archive-list ]] || return 1
    while IFS= read -r entry; do
        [[ $entry =~ ^\./([A-Za-z0-9._/-]+)?$ && $entry != *'/../'* && $entry != */.. && $entry != *'//'* ]] || return 1
    done < "$work/besu-archive-list"
    tar -tvzf "$archive" 2>/dev/null | awk 'substr($0,1,1)!="d" && substr($0,1,1)!="-" {exit 1}' || return 1
    tar -xzf "$archive" -C "$destination" --no-same-owner --no-same-permissions --keep-old-files
}
besu_start_restored() {
    [[ $(docker inspect --format '{{.State.Running}}' "$besu_source") == false ]] || return 1
    besu_start "$besu_target" "$work/besu-target" besu-restored
}
besu_restore_setup() {
    local tools_image=${BACKUP_CHAIN_TOOLS_IMAGE:-napay/chain-tools:backup-drill}
    local node_image=${BACKUP_BESU_IMAGE:-hyperledger/besu:26.9.0} stopped
    besu_image_id=$(docker image inspect --format '{{.Id}}' "$node_image" 2>/dev/null) || fail 'Besu fixture image must exist locally'
    besu_tools_image_id=$(docker image inspect --format '{{.Id}}' "$tools_image" 2>/dev/null) || fail 'build the existing chain tools image before this drill'
    besu_source="$run-besu-source"; besu_target="$run-besu-target"; besu_network="$run-besu-net"
    docker network create --internal --label "napay.backup-besu-drill=$run" "$besu_network" >/dev/null
    mkdir "$work/besu-source" "$work/besu-target" "$work/besu-evidence"
    [[ $(docker network inspect --format '{{.Internal}}' "$besu_network") == true ]] || fail 'Besu fixture network has egress'
    besu_prepare_native
    besu_tools --network none -e CHAIN_ID=2118038 -e CHAIN_BLOCK_PERIOD=1 -e CHAIN_FAUCET=1 \
        -v "$work/besu-source:/data" "$besu_tools_image_id" node init.mjs > "$work/besu-init.log" 2>&1
    besu_start "$besu_source" "$work/besu-source" besu-source
    besu_wait "$besu_source" besu-source
    besu_tools --network "$besu_network" -e CHAIN_ID=2118038 -e CHAIN_RPC_URL=http://besu-source:8545 \
        -v "$work/besu-source:/data" "$besu_tools_image_id" node deploy.mjs > "$work/besu-deploy.log" 2>&1
    besu_tools --network "$besu_network" -e PROBE_MODE=seed -e CHAIN_RPC_URL=http://besu-source:8545 \
        -v "$work/besu-source:/data:ro" -v "$work/besu-evidence:/evidence" \
        -v "$root/tests/fixtures/backup-offsite/besu-probe.mjs:/tools/besu-probe.mjs:ro" \
        "$besu_tools_image_id" node besu-probe.mjs > "$work/besu-seed.log" 2>&1
    grep -q '^PASS:' "$work/besu-seed.log" || fail 'source token state probe failed'
    pass 'new synthetic QBFT chain and TTS transfer are isolated from production'
    if besu_cold_backup; then fail 'hot snapshot accepted'; fi
    [[ ! -e $work/chain.tar.gz ]] || fail 'hot snapshot artifact'
    pass 'physical snapshot of a running validator is refused'
    if besu_start_restored; then fail 'duplicate active validator allowed'; fi
    [[ -z $(docker ps -aq --filter "name=^/$besu_target$") ]] || fail 'duplicate validator created'
    pass 'starting restored identity while source is active is refused'
    docker stop --timeout 60 "$besu_source" >/dev/null
    stopped=$(docker inspect --format '{{.State.ExitCode}}:{{.State.OOMKilled}}:{{.State.Running}}' "$besu_source")
    [[ $stopped == 0:false:false || $stopped == 143:false:false ]] || fail 'source was not stopped cleanly'
    besu_cold_backup
    pass 'cold snapshot includes the existing chain database, genesis and private fixture identities'
}
besu_restore_verify() {
    fixture_download_member chain.tar.gz.gpg chain.gpg
    pass 'cold Besu archive downloaded from the remote manifest has the expected ciphertext hash'
    cp "$work/download/chain.gpg" "$work/download/bad-chain.gpg"
    truncate -s "$(( $(stat -c '%s' "$work/download/bad-chain.gpg") - 16 ))" "$work/download/bad-chain.gpg"
    if fixture_recover_gzip "$work/download/bad-chain.gpg" "$work/bad-chain.tar.gz"; then fail 'damaged chain ciphertext accepted'; fi
    [[ ! -e $work/bad-chain.tar.gz ]] || fail 'failed chain recovery published plaintext'
    pass 'damaged chain ciphertext is rejected before archive extraction'
    fixture_recover_gzip "$work/download/chain.gpg" "$work/recovered-chain.tar.gz"
    cmp "$work/recovered-chain.tar.gz" "$work/chain.tar.gz"
    mkdir "$work/besu-evil" "$work/besu-negative-target"
    printf 'fixture\n' > "$work/besu-evil/payload"
    tar -C "$work/besu-evil" -czf "$work/traversal.tar.gz" --transform='s|^payload$|../escape|' payload
    if besu_extract "$work/traversal.tar.gz" "$work/besu-negative-target"; then fail 'archive traversal accepted'; fi
    [[ ! -e $work/escape && -z $(find "$work/besu-negative-target" -mindepth 1 -print -quit) ]] || fail 'archive escaped target'
    pass 'traversal archive is refused before extraction'
    ln -s payload "$work/besu-evil/link"
    tar -C "$work/besu-evil" -czf "$work/link.tar.gz" ./link
    if besu_extract "$work/link.tar.gz" "$work/besu-negative-target"; then fail 'archive symlink accepted'; fi
    pass 'archive links are refused before extraction'
    printf 'preserve\n' > "$work/besu-negative-target/marker"
    if besu_extract "$work/recovered-chain.tar.gz" "$work/besu-negative-target"; then fail 'nonempty chain target accepted'; fi
    grep -qx preserve "$work/besu-negative-target/marker"
    pass 'nonempty recovery target is refused without replacing its files'
    besu_extract "$work/recovered-chain.tar.gz" "$work/besu-target"
    for file in genesis.json key faucet-key accounts.json tts.json; do
        cmp -s "$work/besu-source/$file" "$work/besu-target/$file" || fail 'recovered chain identity mismatch'
    done
    [[ $(stat -c '%a' "$work/besu-target/key") == 600 && $(stat -c '%u' "$work/besu-target/key") == "$(id -u)" ]] || fail 'restored key ownership or mode'
    pass 'restored genesis, keys and token metadata match without exposing key material'
    besu_start_restored
    [[ $(docker inspect --format '{{.Image}}' "$besu_target") == "$besu_image_id" \
        && $(docker inspect --format '{{.State.Running}}' "$besu_source") == false ]] || fail 'source active or image changed during restore'
    besu_wait "$besu_target" besu-restored
    besu_tools --network "$besu_network" -e PROBE_MODE=verify -e CHAIN_RPC_URL=http://besu-restored:8545 \
        -v "$work/besu-target:/data:ro" -v "$work/besu-evidence:/evidence:ro" \
        -v "$root/tests/fixtures/backup-offsite/besu-probe.mjs:/tools/besu-probe.mjs:ro" \
        "$besu_tools_image_id" node besu-probe.mjs > "$work/besu-verify.log" 2>&1
    [[ $(grep -c '^PASS:' "$work/besu-verify.log") == 3 ]] || fail 'restored chain probe incomplete'
    cat "$work/besu-verify.log"
    pass 'restored node uses the exact source image with no concurrent duplicate validator'
}
