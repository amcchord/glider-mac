<?php
declare(strict_types=1);

// The packer appends the default index.html after this block. Never
// reflect a query value into the page or use it as a filesystem path.
$value = $_GET['house'] ?? '';
if (is_string($value) && trim($value) !== '') {
    $key = strtolower(trim($value));
    $catalog = json_decode(file_get_contents(__DIR__.'/houses.json'), true, 16, JSON_THROW_ON_ERROR);
    $id = null;
    foreach ($catalog as $house) {
        if ($house['id'] === $key) {
            $id = $house['id'];
            break;
        }
        if ($id === null && (strtolower($house['name']) === $key ||
            preg_replace('/^(classic|pro)-/', '', $house['id']) === $key)) {
            $id = $house['id'];
        }
    }
    if ($id !== null) {
        readfile(__DIR__.'/previews/'.$id.'.html');
        exit;
    }
}
?>
