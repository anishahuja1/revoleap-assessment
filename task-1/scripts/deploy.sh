#!/usr/bin/env bash
# UNTESTED. Usage: deploy.sh <cluster> <sha256:digest>
# Needs: aws CLI, jq, and ECR_REPOSITORY_URI in the environment.
set -euo pipefail
cluster=$1 digest=$2 service=placement-api
image="${ECR_REPOSITORY_URI:?}@${digest}"

current=$(aws ecs describe-services --cluster "$cluster" --services "$service" \
  --query 'services[0].taskDefinition' --output text)

# Copy the current task definition, changing only the image of the app container.
new_def=$(aws ecs describe-task-definition --task-definition "$current" \
  --query taskDefinition --output json |
  jq --arg img "$image" --arg name "$service" '
    (.containerDefinitions[] | select(.name == $name) | .image) = $img
    | del(.taskDefinitionArn, .revision, .status, .requiresAttributes,
          .compatibilities, .registeredAt, .registeredBy)')

new=$(aws ecs register-task-definition --cli-input-json "$new_def" \
  --query 'taskDefinition.taskDefinitionArn' --output text)

aws ecs update-service --cluster "$cluster" --service "$service" \
  --task-definition "$new" >/dev/null
aws ecs wait services-stable --cluster "$cluster" --services "$service"

# If the circuit breaker rolled back, the service is "stable" on the OLD version.
# Fail the release in that case instead of reporting success.
running=$(aws ecs describe-services --cluster "$cluster" --services "$service" \
  --query 'services[0].taskDefinition' --output text)
[[ "$running" == "$new" ]] || { echo "Rolled back to $running" >&2; exit 1; }
