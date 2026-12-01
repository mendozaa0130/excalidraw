#!/usr/bin/env bash
# Regenerates every diagram in the final report from its PlantUML source.
# Requires PlantUML (e.g. `brew install plantuml`, which also needs Java and Graphviz).
# Usage: docs/sad-diagrams/render.sh
set -euo pipefail
cd "$(dirname "$0")"
plantuml -tpng ./*.puml
echo "Rendered: $(ls ./*.png | wc -l | tr -d ' ') PNG files in $(pwd)"
