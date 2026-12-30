#!/usr/bin/env bash
# Run from the existing application's root after a successful azd provision.
# No firewall rule will be added until the expected F1 and SQL free settings
# have been verified against the actual Azure resources.
set -euo pipefail

ENV_NAME="${1:-az305-lab}"
get() { azd env get-value "$1" -e "$ENV_NAME"; }
SUBSCRIPTION="$(get AZURE_SUBSCRIPTION_ID)"
RG="$(get AZURE_RESOURCE_GROUP)"
APP="$(get AZURE_WEB_APP_NAME)"
SQL="$(get AZURE_SQL_SERVER_NAME)"
DB="$(get AZURE_SQL_DATABASE_NAME)"
WORKSPACE="$(get AZURE_LOG_ANALYTICS_NAME)"

for v in "$SUBSCRIPTION" "$RG" "$APP" "$SQL" "$DB" "$WORKSPACE"; do
  if [[ -z "$v" ]]; then
    echo "Provisioning outputs are missing; stop and verify the Azure environment." >&2
    exit 1
  fi
done

db_id="/subscriptions/$SUBSCRIPTION/resourceGroups/$RG/providers/Microsoft.Sql/servers/$SQL/databases/$DB"
plan_id="$(az webapp show --subscription "$SUBSCRIPTION" -g "$RG" -n "$APP" --query 'appServicePlanId || serverFarmId' -o tsv)"
plan_sku="$(az resource show --ids "$plan_id" --subscription "$SUBSCRIPTION" --query sku.name -o tsv)"
free="$(az resource show --ids "$db_id" --subscription "$SUBSCRIPTION" --api-version 2023-08-01 --query properties.useFreeLimit -o tsv)"
behavior="$(az resource show --ids "$db_id" --subscription "$SUBSCRIPTION" --api-version 2023-08-01 --query properties.freeLimitExhaustionBehavior -o tsv)"

if [[ "$plan_sku" != "F1" || "${free,,}" != "true" || "$behavior" != "AutoPause" ]]; then
  printf 'STOP: expected F1 / true / AutoPause, got %s / %s / %s.\n' "$plan_sku" "$free" "$behavior" >&2
  echo "Do not deploy. Inspect the resources and delete unexpected paid resources." >&2
  exit 1
fi
printf 'Verified App Service=%s, SQL free=%s, SQL exhaustion behavior=%s.\n' "$plan_sku" "$free" "$behavior"

quota="$(az monitor log-analytics workspace show --subscription "$SUBSCRIPTION" -g "$RG" -n "$WORKSPACE" --query workspaceCapping.dailyQuotaGb -o tsv)"
printf 'Workspace daily cap: %s GB/day\n' "$quota"
if ! awk -v cap="$quota" 'BEGIN {exit !(cap ~ /^[0-9]+([.][0-9]+)?$/ && cap > 0 && cap <= 0.1)}'; then
  echo "STOP: workspace cap is missing or exceeds 0.1 GB/day. Check the cap in the portal before deploying." >&2
  exit 1
fi

# SQL public access uses an explicit IP allowlist, NOT the 0.0.0.0 rule.
# Shared App Service egress IPs may change and are not dedicated to this app.
ips="$(az webapp show --subscription "$SUBSCRIPTION" -g "$RG" -n "$APP" --query outboundIpAddresses -o tsv)"
if [[ -z "$ips" || "$ips" == "None" || "$ips" == "null" ]]; then
  echo "STOP: no App Service outbound IP addresses returned." >&2
  exit 1
fi
IFS=',' read -r -a addresses <<< "$ips"
for ip in "${addresses[@]}"; do
  # Refuse non-IPv4 values or the special all-Azure-services 0.0.0.0.
  if [[ ! "$ip" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ || "$ip" == '0.0.0.0' ]]; then
    echo "STOP: unexpected outbound IP format: $ip" >&2
    exit 1
  fi
done
for ip in "${addresses[@]}"; do
  az sql server firewall-rule create --subscription "$SUBSCRIPTION" \
    -g "$RG" -s "$SQL" -n "app-outbound-${ip//./-}" \
    --start-ip-address "$ip" --end-ip-address "$ip" --output none
done
echo "SQL firewall configured for ${#addresses[@]} current App Service outbound addresses."
echo "Wait a few minutes for propagation, then deploy with: azd deploy -e $ENV_NAME"
