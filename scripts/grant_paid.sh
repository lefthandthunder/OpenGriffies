#!/usr/bin/env bash
# Grant or revoke chillboyzclub paid by hand (until checkout is wired up).
#   scripts/grant_paid.sh someone@example.com            # grant
#   scripts/grant_paid.sh someone@example.com --revoke   # revoke
#   scripts/grant_paid.sh someone@example.com --trial    # start a trial (remove it with --revoke-trial)
# The app picks it up on its next account check (Settings > Refresh plan, or within 6 hours).
set -euo pipefail
email="${1:?email required}"
action="${2:-}"
region="${AWS_REGION:-us-east-2}"
stack="${ACCOUNTS_STACK:-chillboyzclub-accounts}"
pool=$(aws cloudformation describe-stacks --region "$region" --stack-name "$stack" \
  --query "Stacks[0].Outputs[?OutputKey=='UserPoolId'].OutputValue" --output text)
user=$(aws cognito-idp list-users --region "$region" --user-pool-id "$pool" \
  --filter "email = \"$email\"" --query 'Users[0].Username' --output text)
if [ -z "$user" ] || [ "$user" = "None" ]; then echo "No member with email $email" >&2; exit 1; fi
if [ "$action" = "--revoke" ]; then
  aws cognito-idp admin-remove-user-from-group --region "$region" --user-pool-id "$pool" --username "$user" --group-name paid
  echo "Revoked paid for $email"
elif [ "$action" = "--trial" ]; then
  aws cognito-idp admin-add-user-to-group --region "$region" --user-pool-id "$pool" --username "$user" --group-name trial
  echo "Started a trial for $email. Remove it after 7 days with --revoke-trial."
elif [ "$action" = "--revoke-trial" ]; then
  aws cognito-idp admin-remove-user-from-group --region "$region" --user-pool-id "$pool" --username "$user" --group-name trial
  echo "Ended the trial for $email"
else
  aws cognito-idp admin-add-user-to-group --region "$region" --user-pool-id "$pool" --username "$user" --group-name paid
  echo "Granted paid to $email"
fi
