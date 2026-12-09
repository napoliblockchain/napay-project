<?php
// Synthetic inputs only. No application bootstrap, database, config or account data.
require '/legacy-vendor/autoload.php';
require '/legacy-vendor/yiisoft/yii2/Yii.php';
$security = new yii\base\Security();
$cases = [];
$add = static function (string $id, $password, $hash, string $worker) use (&$cases, $security): void {
    try {
        $php = $security->validatePassword($password, $hash) ? 'match' : 'mismatch';
    } catch (Throwable $e) {
        $php = 'rejected';
    }
    $cases[] = compact('id', 'password', 'hash', 'worker', 'php');
};
$samples = [
    'ascii' => 'Synthetic-only-password-4!x',
    'utf8' => "Synthetic-\u{00e8}-\u{1f680}-password",
    'ascii72' => str_repeat('A', 72),
    'ascii73' => str_repeat('A', 72) . 'B',
    'utf8-boundary' => str_repeat('A', 71) . "\u{00e8}",
];
foreach ($samples as $name => $password) {
    $hash = $security->generatePasswordHash($password);
    if (!str_starts_with($hash, '$2y$13$')) throw new RuntimeException('Unexpected Yii hash format or cost.');
    $add($name . '-correct', $password, $hash, 'match');
    $add($name . '-wrong', 'Wrong-synthetic-password', $hash, 'mismatch');
    if ($name === 'ascii73') $add('bcrypt72-byte-truncation', str_repeat('A', 72) . 'C', $hash, 'match');
    if ($name === 'ascii') $base = $hash;
}
foreach (['2a', '2x', '2b'] as $prefix) {
    foreach (['ascii', 'utf8'] as $name) {
        // crypt computes the actual selected variant; do not relabel an existing digest.
        $hash = crypt($samples[$name], '$' . $prefix . '$13$' . substr($base, 7, 22));
        if (strlen($hash) !== 60) throw new RuntimeException('PHP crypt variant unavailable.');
        $supported = $prefix === '2a';
        $add($prefix . '-' . $name . '-correct', $samples[$name], $hash, $supported ? 'match' : 'unsupported');
        $add($prefix . '-' . $name . '-wrong', 'Wrong-synthetic-password', $hash, $supported ? 'mismatch' : 'unsupported');
    }
}
$add('empty-password', '', $base, 'invalid');
$add('non-string-password', ['synthetic'], $base, 'invalid');
$add('empty-hash', $samples['ascii'], '', 'invalid');
$add('short-hash', $samples['ascii'], substr($base, 0, 40), 'invalid');
$add('hash-invalid-alphabet', $samples['ascii'], substr($base, 0, 59) . '!', 'invalid');
$add('hash-with-suffix', $samples['ascii'], $base . 'trailing', 'invalid');
$add('unsupported-algorithm', $samples['ascii'], '$argon2id$synthetic', 'invalid');
// Yii rejects cost31 before password_verify; never evaluate a cost30 fixture.
$add('cost31-rejected', $samples['ascii'], substr_replace($base, '31', 4, 2), 'unsupported');
$add('nul-password', $samples['ascii'] . "\0trailing", $base, 'unsupported');
$add('password-over-spike-limit', str_repeat('Z', 1025), $base, 'unsupported');
echo json_encode(['php_version' => PHP_VERSION, 'yii_version' => Yii::getVersion(), 'cost' => 13, 'cases' => $cases], JSON_THROW_ON_ERROR);
