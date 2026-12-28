# Queue a stock report for the next cron tick

A shop has 350 units on hand. How often would it run out in a month?
This example runs one million simulations with synthetic demand. You can
disconnect after saving the request and come back for the result.

The app has no web port. Piku runs a short Node.js process every five
minutes. It takes one pending report from SQLite, or exits if idle. The
TypeScript calculation and queue live together in the app's
`$DATA_ROOT/forecast-worker` on one host. Keep this directory across deploys.
Piku apps share a Unix user. Only run trusted apps here. A crash can repeat
the calculation, so keep side effects like sending email out of it.

## Deploy

Pick an unused app name. Even `destroy` keeps the app's data. The script
refuses to run a previous app's worker if its setup marker in `$VIRTUAL_ENV`
is missing.

Use npm 11 and Node 24.24+ on 24.x or 26.15.1+ on 26.x. With nodeenv, Piku
requests Node 24.24.0 from `ENV`. Otherwise put `node` and `npm` on the Piku
user's PATH. Review the pinned package before pushing. Copy just this folder
into a new directory and run these commands there, replacing `your_server`
with your Piku host and `stockreport` with the chosen name.

```sh
git init
git add ENV Procfile README.md package.json report.json report.sh
git commit -m "Run a stock report on a schedule"
git remote add piku piku@your_server:stockreport
git push piku HEAD:master
```

A push can succeed even if npm or release fails. Wait for `"ok":true`
from the release check. On a fresh data directory, create the worker
and an empty queue once. Wait for `Queue ready`. Keep the supplied
`report.json` unchanged. Setup saves it for the fixed request ID
`stock-350`, so a later push cannot correct an input already queued.

```sh
ssh piku@your_server run stockreport sh report.sh init
```

Save one request. This is the only step that submits work.

```sh
ssh piku@your_server run stockreport sh report.sh request
```

## Check a saved request

Even if you missed the reply or a later release failed, use the same check.

```sh
ssh piku@your_server run stockreport sh report.sh confirm
```

Read the output. Piku can return SSH success when the command fails.

- For `pending`, wait until after the next tick and check again. If it stays
  pending, watch `ssh piku@your_server logs stockreport cron` for the next tick.
- For `succeeded`, read the result below.
- For `conflict`, a missing record or any error, stop and check the original
  files and disk. Never run `init` to recover an existing job.

```sh
ssh piku@your_server run stockreport sh report.sh result-checked
```

Expect `{"trials":1000000,"stockouts":64236,"totalShortfall":946868}`.
Demand exceeded 350 units in about 6.4% of the simulated months.

## Redeploy

Run `ssh piku@your_server deploy stockreport` and check the same receipt
again. Keep both the environment and the data directory. Do not run
`init` again.

Piku can schedule cron before the release command finishes. Changing
`report.json` fails the release check, but a pending request can still run.
Reads check the fixed ID `stock-350` against the original input bytes. If
the script is unavailable, inspect the receipt from a trusted shell in the
original `$DATA_ROOT/forecast-worker` directory on the host.

```sh
node first-job/worker.mjs confirm stock-350 --input-file report.json
```
