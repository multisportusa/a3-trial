#!/bin/sh
# Stand-in for the layer rule (the trial tests GitHub's mechanics, not Swift): Domain may import only Foundation.
root=${1:?root}; bad=$(grep -rhE '^[[:space:]]*import[[:space:]]+' "$root/Sources/Domain" 2>/dev/null | grep -vE 'import[[:space:]]+Foundation[[:space:]]*$')
if [ -n "$bad" ]; then echo "layer rule broken in Domain: $bad"; exit 1; fi
echo "layer rule holds"
