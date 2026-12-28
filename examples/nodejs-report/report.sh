#!/bin/sh
set -eu
umask 077
input=$PWD/report.json
cli=${VIRTUAL_ENV:?Missing Piku app environment}/node_modules/.bin/primitive-first-worker
ready=$VIRTUAL_ENV/forecast-ready
if [ "$1" = release ] || [ "$1" = init ]; then
    # A failed npm install can leave an older version in Piku's prefix.
    node -e 'const name = "@primitivesystemsdev/first-worker";
        const pkg = require(process.env.VIRTUAL_ENV + "/node_modules/" + name + "/package.json");
        if (pkg.version !== require("./package.json").dependencies[name])
            throw Error("Check the installed worker version");
        const sample = {seed: 2026, stock: 350, trials: 1000000};
        if (!require("node:util").isDeepStrictEqual(require("./report.json"), sample)) {
            console.error("Restore the original report.json for stock-350");
            process.exitCode = 1;
        }'
fi
cd "${DATA_ROOT:?Missing Piku app data directory}"
worker=first-job/worker.mjs

# Piku keeps the data directory even after destroy. A new app must opt in.
if [ -f "$ready" ]; then
    [ -f forecast-worker/report.json ] || { echo 'Missing original data' >&2; exit 1; }
elif [ -e forecast-worker ]; then
    echo 'Found an earlier or incomplete setup. Check the original data.' >&2
    exit 1
fi

case "$1" in
    release)
        if [ -f "$ready" ]; then
            cmp "$input" forecast-worker/report.json
            (cd forecast-worker && node "$worker" summary)
        fi
        exec "$cli" --check-input < "$input" ;;
    init)
        "$cli" --check-input < "$input" >/dev/null || {
            echo 'Run the release check and restore report.json before setup.' >&2
            exit 1
        }
        "$cli" --init --forecast --separate-state >/dev/null
        cd forecast-worker
        node "$worker" prepare-state >/dev/null
        cp "$input" report.json
        : > "$ready"
        echo "Queue ready" ;;
    tick)
        [ -f "$ready" ] || exit 0
        cd forecast-worker
        exec node "$worker" work-next ;;
    request|confirm|result-checked)
        cd forecast-worker
        if [ "$1" = request ]; then cmp "$input" report.json; fi
        exec node "$worker" "$1" stock-350 --input-file report.json ;;
    *) echo 'Expected release, init, tick, request, confirm or result-checked' >&2
       exit 2 ;;
esac
