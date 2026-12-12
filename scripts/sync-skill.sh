#!/bin/zsh
# Copies the skills and the first-setup guide into the app's resources, so
# Settings > Skills hands out the same text as the repo. Edit the sources
# (skill/SKILL.md, skill/OPERATOR.md, docs/FIRST-SETUP.md), never the copies.
# Run by build.sh and release.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=OpsManual/Resources/skill
cp skill/SKILL.md "$DEST/SKILL.md"
cp skill/OPERATOR.md "$DEST/OPERATOR.md"
cp docs/FIRST-SETUP.md "$DEST/FIRST-SETUP.md"
