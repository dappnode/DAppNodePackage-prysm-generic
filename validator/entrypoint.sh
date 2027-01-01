#!/bin/sh

if [ "$NETWORK" = "sepolia" ]; then
    echo "[INFO - entrypoint] sepolia network does not require validator service"
    exit 0
fi

SUPPORTED_NETWORKS="sepolia lukso hoodi mainnet"
MEVBOOST_FLAG_KEY="--enable-builder"
SKIP_MEVBOOST_URL="true"
CLIENT="prysm"

# shellcheck disable=SC1091
. /etc/profile.d/consensus_tools.sh

VALID_GRAFFITI=$(get_valid_graffiti "${GRAFFITI}")
VALID_FEE_RECIPIENT=$(get_valid_fee_recipient "${FEE_RECIPIENT_ADDRESS}")
SIGNER_API_URL=$(get_signer_api_url "${NETWORK}" "${SUPPORTED_NETWORKS}")
BEACON_API_URL=$(get_beacon_api_url "${NETWORK}" "${SUPPORTED_NETWORKS}" "${CLIENT}")
MEVBOOST_FLAG=$(get_mevboost_flag "${NETWORK}" "${MEVBOOST_FLAG_KEY}" "${SKIP_MEVBOOST_URL}")

# Extract base URL. This assumes BEACON_API_URL will has the following format: http://<domain>:<port>
# Example: http://localhost:4000 -> localhost
BEACON_DOMAIN="$(echo "$BEACON_API_URL" | cut -d'/' -f3 | cut -d':' -f1)"

case "$NETWORK" in
"hoodi")
    NETWORK_FLAGS="--hoodi"
    ;;
"lukso")
    NETWORK_FLAGS="--chain-config-file=${LUKSO_CONFIG_PATH}"
    ;;
"mainnet")
    NETWORK_FLAGS="--mainnet"
    ;;
"sepolia")
    NETWORK_FLAGS="--sepolia"
    ;;
*)
    echo "[ERROR - entrypoint] Unsupported network: $NETWORK"
    exit 1
    ;;
esac

# StakingBrain adds and removes public keys through the Keymanager API.
# Reload the current API-managed set on every restart instead of using stale keys.
REMOTE_KEYS_FILE="${DATA_DIR}/remote-keys.txt"
if ! mkdir -p "$DATA_DIR" || ! printf '' > "$REMOTE_KEYS_FILE"; then
    echo "[ERROR - entrypoint] Could not initialize remote public key file: $REMOTE_KEYS_FILE"
    exit 1
fi

# The validator queries every listed beacon node all the time (active-active),
# so the backup nodes are appended to the local one.
BEACON_REST_API_PROVIDER="${BEACON_API_URL}"
if [ -n "${BACKUP_BEACON_NODES}" ]; then
    BEACON_REST_API_PROVIDER="${BEACON_REST_API_PROVIDER},${BACKUP_BEACON_NODES}"
fi

FLAGS="--datadir=$DATA_DIR \
    --wallet-dir=$WALLET_DIR \
    --monitoring-host=0.0.0.0 \
    --beacon-rest-api-provider=${BEACON_REST_API_PROVIDER} \
    --beacon-rpc-provider=${BEACON_DOMAIN}:4000 \
    --validators-external-signer-url=$SIGNER_API_URL \
    --validators-external-signer-key-file=$REMOTE_KEYS_FILE \
    --http-host=0.0.0.0 \
    --http-port=$VALIDATOR_API_PORT \
    --http-cors-domain=http://0.0.0.0:$VALIDATOR_API_PORT \
    --graffiti=$VALID_GRAFFITI \
    --suggested-fee-recipient=$VALID_FEE_RECIPIENT \
    --verbosity=$VERBOSITY \
    --web \
    --accept-terms-of-use \
    --keymanager-token-file=${WALLET_DIR}/auth-token \
    --enable-doppelganger ${NETWORK_FLAGS} ${MEVBOOST_FLAG} ${EXTRA_OPTS}"

echo "[INFO - entrypoint] Starting validator with flags: $FLAGS"

# shellcheck disable=SC2086
exec /validator $FLAGS
