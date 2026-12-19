#!/usr/bin/env bash
# Privacy invariant: network may live ONLY in Routing/ and Ingestion/ASR/ (the optional,
# release-gated cloud transcriber). Brain / Knowledge / Retrieval / Storage / Experts / Export /
# UI / Core must never touch the network. Comment-only lines excluded.
set -uo pipefail
MATCHES=$(grep -rnE "URLSession|URLRequest|\.dataTask" Kalsmritikosh/ --include="*.swift" 2>/dev/null \
  | grep -vE "^Kalsmritikosh/Routing/" \
  | grep -vE "^Kalsmritikosh/Ingestion/ASR/" \
  | grep -vE ':[0-9]+:[[:space:]]*(//|\*|/\*)' || true)
if [ -n "$MATCHES" ]; then
  echo "::error::Network call found in an evidence/answer layer — privacy contract violation"
  echo "$MATCHES"
  exit 1
fi
# 3D kit §7 stage 7: the 3D map (shared core, Metal UI, both adapters) uses no network API at all.
MAP3D=$(grep -nE "URLSession|URLRequest|\.dataTask|NWConnection|NWPathMonitor|import Network|CFStream|CFSocket|socket\(" \
  SyncCore/SpatialMapUI/*.swift SyncCore/SpatialMapUI/*.metal SyncCore/CaseDomain/SpatialMap/*.swift \
  Kalsmritikosh/UI/MacSpatialAdapter.swift KalsmritikoshViewer/ViewerSpatialAdapter.swift 2>/dev/null \
  | grep -vE ':[0-9]+:[[:space:]]*(//|\*|/\*)' || true)
if [ -n "$MAP3D" ]; then
  echo "::error::Network API found in the 3D map code"
  echo "$MAP3D"
  exit 1
fi
echo "No network calls in the evidence/answer layers or the 3D map."
