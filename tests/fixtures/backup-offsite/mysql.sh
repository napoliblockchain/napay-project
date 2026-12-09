#!/usr/bin/env bash
# Optional synthetic MySQL extension for the existing isolated TLS S3 fixture.
source "$root/tests/fixtures/backup-offsite/recovery.sh"
mysql_source=''; mysql_target=''
mysql_volumes=()
mysql_database=napay_restore_fixture
mysql_restore_cleanup() {
    local name
    for name in "$mysql_source" "$mysql_target"; do
        [[ -n $name ]] || continue
        if [[ $(docker inspect --format '{{index .Config.Labels "napay.backup-drill"}}' "$name" 2>/dev/null || true) == "$run" ]]; then
            docker rm -f "$name" >/dev/null 2>&1 || true
        fi
    done
    for name in "${mysql_volumes[@]}"; do docker volume rm "$name" >/dev/null 2>&1 || true; done
}
mysql_tool() { local container=$1; shift; docker exec -i "$container" sh /opt/fixture/mysql-tools.sh "$@"; }
mysql_query() {
    local container=$1 sql=$2
    docker exec "$container" mysql --defaults-extra-file=/run/secrets/client.cnf \
        --batch --skip-column-names "$mysql_database" -e "$sql"
}
mysql_wait() {
    local container=$1 attempt
    for attempt in $(seq 1 90); do
        if mysql_tool "$container" health >/dev/null 2>&1; then return; fi
        [[ $(docker inspect --format '{{.State.Running}}' "$container") == true ]] || fail 'MySQL fixture stopped during startup'
        sleep 2
    done
    fail 'MySQL fixture startup timed out'
}
mysql_restore_setup() {
    local image=${BACKUP_MYSQL_IMAGE:-mysql:8.4} tools=${NAPAY_MYSQL_TOOLS_FILE:-$root/napay/docker/mysql-tools.sh}
    local name volume
    [[ $tools == /* && -f $tools && ! -L $tools && $tools == "$(realpath -e "$tools")" ]] \
        || fail 'set NAPAY_MYSQL_TOOLS_FILE to the existing canonical Napay mysql-tools.sh'
    docker image inspect "$image" >/dev/null 2>&1 || fail 'MySQL fixture image must already exist locally'
    mysql_source="$run-mysql-source"; mysql_target="$run-mysql-target"
    openssl rand -hex 32 > "$work/mysql-password"
    printf '[client]\nuser=root\npassword=%s\nprotocol=socket\n' "$(cat "$work/mysql-password")" > "$work/mysql-client.cnf"
    for name in "$mysql_source" "$mysql_target"; do
        volume="$name-data"
        if docker volume inspect "$volume" >/dev/null 2>&1; then fail 'fixture volume name already exists'; fi
        docker volume create --label "napay.backup-drill=$run" "$volume" >/dev/null
        mysql_volumes+=("$volume")
        docker run -d --pull=never --name "$name" --label "napay.backup-drill=$run" --network none \
            --security-opt no-new-privileges --memory 768m --cpus 1 --pids-limit 128 \
            -e MYSQL_DATABASE="$mysql_database" -e MYSQL_ROOT_PASSWORD_FILE=/run/secrets/root-password \
            -v "$work/mysql-password:/run/secrets/root-password:ro" \
            -v "$work/mysql-client.cnf:/run/secrets/client.cnf:ro" \
            -v "$tools:/opt/fixture/mysql-tools.sh:ro" -v "$volume:/var/lib/mysql" \
            --tmpfs /tmp:rw,noexec,nosuid,nodev,size=32m \
            --tmpfs /var/run/mysqld:rw,nosuid,nodev,size=16m \
            "$image" --event-scheduler=OFF --local-infile=OFF --skip-log-bin >/dev/null
    done
    mysql_wait "$mysql_source"; mysql_wait "$mysql_target"
    for name in "$mysql_source" "$mysql_target"; do
        [[ $(docker inspect --format '{{.HostConfig.NetworkMode}}' "$name") == none \
            && $(docker inspect --format '{{len .HostConfig.PortBindings}}' "$name") == 0 ]] || fail 'MySQL fixture isolation'
        [[ $(mysql_query "$name" 'SELECT @@event_scheduler;') == OFF ]] || fail 'event scheduler not disabled'
    done
    pass 'source and target MySQL are disposable, networkless and have no published ports or event jobs'
    cat > "$work/mysql-fixture.sql" <<'SQL'
CREATE TABLE migration (version VARCHAR(180) PRIMARY KEY, apply_time INT NOT NULL);
INSERT INTO migration VALUES ('m261202_000000_restore_fixture', 1796169600);
CREATE TABLE members (id INT PRIMARY KEY, email VARCHAR(100), opaque VARBINARY(32), balance DECIMAL(20,8), note VARCHAR(80) CHARACTER SET utf8mb4);
INSERT INTO members VALUES (1,'fixture@example.invalid',0x0041FF000A5C,1234.56000000,CONVERT(0x4E61706F6C692063616666C3A8 USING utf8mb4));
CREATE TABLE audit_log (id INT PRIMARY KEY AUTO_INCREMENT, payment_id INT NOT NULL);
CREATE TABLE payments (id INT PRIMARY KEY, member_id INT NOT NULL, amount DECIMAL(20,8), CONSTRAINT fk_fixture_member FOREIGN KEY(member_id) REFERENCES members(id));
CREATE TRIGGER fixture_payment_audit AFTER INSERT ON payments FOR EACH ROW INSERT INTO audit_log(payment_id) VALUES(NEW.id);
INSERT INTO payments VALUES (1,1,10.50000000);
CREATE VIEW payment_totals AS SELECT member_id,SUM(amount) AS total FROM payments GROUP BY member_id;
CREATE PROCEDURE fixture_total() READS SQL DATA SELECT SUM(amount) AS total FROM payments;
CREATE EVENT fixture_event ON SCHEDULE EVERY 1 DAY STARTS '2030-01-01 00:00:00' DO SELECT 1;
SQL
    mysql_tool "$mysql_source" restore --confirm-empty-target < "$work/mysql-fixture.sql" > "$work/mysql-import.log" 2>&1
    mysql_snapshot_sql="SELECT id,email,HEX(opaque),CAST(balance AS CHAR),HEX(note) FROM members ORDER BY id;
SELECT version,apply_time FROM migration ORDER BY version;
SELECT id,member_id,CAST(amount AS CHAR) FROM payments ORDER BY id;
SELECT id,payment_id FROM audit_log ORDER BY id;
SELECT member_id,CAST(total AS CHAR) FROM payment_totals ORDER BY member_id;
SELECT TABLE_NAME,TABLE_TYPE FROM information_schema.TABLES WHERE TABLE_SCHEMA='napay_restore_fixture' ORDER BY TABLE_NAME;
SELECT ROUTINE_NAME,ROUTINE_TYPE,ROUTINE_DEFINITION,SQL_MODE,SQL_DATA_ACCESS,SECURITY_TYPE FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA='napay_restore_fixture' ORDER BY ROUTINE_NAME;
SELECT TRIGGER_NAME,ACTION_TIMING,EVENT_MANIPULATION,ACTION_STATEMENT,SQL_MODE FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='napay_restore_fixture' ORDER BY TRIGGER_NAME;
SELECT EVENT_NAME,STATUS,EVENT_DEFINITION,EVENT_TYPE,INTERVAL_VALUE,INTERVAL_FIELD,STARTS,ON_COMPLETION,SQL_MODE,TIME_ZONE FROM information_schema.EVENTS WHERE EVENT_SCHEMA='napay_restore_fixture' ORDER BY EVENT_NAME;
SELECT CONSTRAINT_NAME,REFERENCED_TABLE_NAME FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA='napay_restore_fixture' AND REFERENCED_TABLE_NAME IS NOT NULL ORDER BY CONSTRAINT_NAME;"
    mysql_query "$mysql_source" "$mysql_snapshot_sql" > "$work/mysql-expected"
    mysql_tool "$mysql_source" backup | gzip -9 > "$work/data.sql.gz.partial"
    gzip -t "$work/data.sql.gz.partial"
    mv "$work/data.sql.gz.partial" "$work/data.sql.gz"
    pass 'real MySQL dump contains synthetic data, migration history, FK, view, trigger, routine and disabled event'
}
mysql_restore_verify() {
    fixture_download_member data.sql.gz.gpg database.gpg
    pass 'database ciphertext downloaded from the remote set matches its manifest checksum'
    cp "$work/download/database.gpg" "$work/download/damaged.gpg"
    truncate -s "$(( $(stat -c '%s' "$work/download/damaged.gpg") - 16 ))" "$work/download/damaged.gpg"
    if fixture_recover_gzip "$work/download/damaged.gpg" "$work/rejected.sql.gz"; then fail 'damaged ciphertext accepted'; fi
    [[ ! -e $work/rejected.sql.gz && -z $(find "$work" -maxdepth 1 -name '.decrypt.*' -print -quit) \
        && $(mysql_query "$mysql_target" "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='napay_restore_fixture';") == 0 ]] \
        || fail 'failed decryption published plaintext or modified target'
    pass 'damaged ciphertext never publishes plaintext and leaves target database empty'
    fixture_recover_gzip "$work/download/database.gpg" "$work/restored.sql.gz"
    cmp "$work/restored.sql.gz" "$work/data.sql.gz"
    gzip -dc "$work/restored.sql.gz" | mysql_tool "$mysql_target" restore --confirm-empty-target > "$work/mysql-restore.log" 2>&1
    mysql_query "$mysql_target" "$mysql_snapshot_sql" > "$work/mysql-restored"
    cmp "$work/mysql-expected" "$work/mysql-restored" || fail 'restored data or schema objects differ'
    pass 'MySQL restore preserves binary/UTF8 values, exact decimals, migrations and schema objects'
    if gzip -dc "$work/restored.sql.gz" | mysql_tool "$mysql_target" restore --confirm-empty-target > "$work/mysql-refused.log" 2>&1; then fail 'nonempty restore target accepted'; fi
    grep -q 'target database is not empty' "$work/mysql-refused.log" || fail 'unexpected restore refusal'
    mysql_query "$mysql_target" "$mysql_snapshot_sql" > "$work/mysql-after-refusal"
    cmp "$work/mysql-expected" "$work/mysql-after-refusal"
    pass 'repeat restore into a nonempty target is refused without modifying its data'
    docker restart --timeout 30 "$mysql_target" >/dev/null
    mysql_wait "$mysql_target"
    mysql_query "$mysql_target" "$mysql_snapshot_sql" > "$work/mysql-restarted"
    cmp "$work/mysql-expected" "$work/mysql-restarted"
    pass 'restored data and objects survive target MySQL restart'
    if mysql_query "$mysql_target" 'INSERT INTO payments VALUES(99,999,1.00000000);' > "$work/mysql-fk.log" 2>&1; then fail 'restored FK not enforced'; fi
    mysql_query "$mysql_target" 'INSERT INTO payments VALUES(2,1,1.25000000);' >/dev/null
    [[ $(mysql_query "$mysql_target" 'SELECT COUNT(*) FROM audit_log;') == 2 \
        && $(mysql_query "$mysql_target" 'CALL fixture_total();') == 11.75000000 ]] || fail 'restored trigger or routine broken'
    pass 'restored FK rejects orphan rows; trigger and stored procedure execute correctly'
}
