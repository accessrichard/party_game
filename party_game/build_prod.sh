#!/usr/bin/env bash
set -euo pipefail

skip_git=false
if [ $# -gt 0 ]; then
    skip_git=true
fi

if [ "$skip_git" = false ]; then
    git reset --hard HEAD
    git pull --ff-only
fi

export VITE_API_URL=
export VITE_SOCKET_URL=
export VITE_API_TIMEOUT=5000
export VITE_GA4_MEASUREMENT_ID='G-YSXHFW8BVQ'

export REACT_APP_API_URL=
export REACT_APP_SOCKET_URL=/socket
export REACT_APP_API_TIMEOUT=5000

export MIX_ENV=prod

npm ci --prefix ../party-game-ui
npm run build --prefix ../party-game-ui
mix deps.get --only prod
mix compile
mix phx.digest
mix phx.gen.release
mix release --overwrite --force
sudo systemctl restart buzzgames.service
