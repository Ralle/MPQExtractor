#!/usr/bin/env bash
# Re-download the sector-shift-0 sample maps (EpicWar map ids below) from prod storage, read-only,
# via the worker container on the server. Needs ssh access to $HOST (default: el).
set -euo pipefail
cd "$(dirname "$0")/.."   # = ours/
HOST="${HOST:-el}"; DIR="${DIR:-/ssdtank/setup/EpicWar}"
JS='require("dotenv").config({path:".env",quiet:true});const{S3}=require("@aws-sdk/client-s3");const s=new S3({region:process.env.AWS_REGION,endpoint:process.env.AWS_ENDPOINT,forcePathStyle:/^(true|1)$/i.test(process.env.AWS_FORCE_PATH_STYLE||"")});s.getObject({Bucket:process.env.AWS_BUCKET,Key:Buffer.from(process.env.K,"base64").toString()}).then(r=>r.Body.pipe(process.stdout)).catch(e=>{console.error(e.message);process.exit(1)})'
for id in $(grep -vE '^\s*(#|$)' tests/epicwar-sample-ids.txt | awk '{print $1}'); do
  k64=$(printf %s "maps/$(( (id + 249) / 250 ))/$id" | base64 -w0)
  printf %s "$JS" | ssh "$HOST" "cd $DIR && docker compose exec -T -e K=$k64 worker node -" > "tests/samples/$id.w3x"
  echo "$id $(stat -c %s tests/samples/$id.w3x) bytes"
done
