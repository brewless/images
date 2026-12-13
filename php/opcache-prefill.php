<?php

// Compiles every PHP file of an application into OPcache's file cache. The build runs it in
// FrankenPHP itself (brewless-opcache-prefill), because OPcache only reads a cache written by the
// same server: the command-line PHP writes one the web server does not take. A file that does
// not compile is left to runtime.

set_time_limit(0);
ini_set('memory_limit', '-1');

$root = rtrim(getenv('BREWLESS_PREFILL_ROOT') ?: '/app', '/');

if (! function_exists('opcache_compile_file') || ! ini_get('opcache.file_cache')) {
    http_response_code(500);
    echo "OPcache with a file cache is not on: nothing compiled.\n";

    return;
}

$skip = ['node_modules', 'storage', 'tests', '.git'];

$files = new RecursiveIteratorIterator(
    new RecursiveCallbackFilterIterator(
        new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS),
        static fn (SplFileInfo $file): bool => ! $file->isLink() && ! ($file->isDir() && in_array($file->getFilename(), $skip, true)),
    ),
);

$paths = [];
foreach ($files as $file) {
    if ($file->isFile() && $file->getExtension() === 'php') {
        $paths[] = $file->getPathname();
    }
}
sort($paths);

// A file that does not compile (a script in a package written for another PHP) ends the request
// with a fatal error no code can catch. The next request goes on after it: the build asks again
// until this answers.
$progress = getenv('BREWLESS_PREFILL_PROGRESS') ?: sys_get_temp_dir().'/brewless-prefill-progress';
$start = (int) @file_get_contents($progress);

for ($index = $start; $index < count($paths); $index++) {
    file_put_contents($progress, (string) ($index + 1));

    try {
        @opcache_compile_file($paths[$index]);
    } catch (Throwable) {
        // A parse error is left to runtime, where the application meets it as it would.
    }
}

echo 'OPcache: '.count($paths)." files seen.\n";
