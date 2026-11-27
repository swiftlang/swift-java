#!/bin/bash
##===----------------------------------------------------------------------===##
##
## This source file is part of the Swift.org open source project
##
## Copyright (c) 2026 Apple Inc. and the Swift.org project authors
## Licensed under Apache License v2.0
##
## See LICENSE.txt for license information
## See CONTRIBUTORS.txt for the list of Swift.org project authors
##
## SPDX-License-Identifier: Apache-2.0
##
##===----------------------------------------------------------------------===##

# [DNM] experiment cleanup: drops the Central Portal deployments of <version>
# under org.swift.swiftjava that Central validated (or rejected) but that were
# not published, together with their OSSRH staging repositories.
#
# Fails if a deployment of <version> is in any other state (still validating,
# publishing or published), or if there is nothing to drop.
#
# Usage: central-drop.sh <version>
# Needs SONATYPE_USER and SONATYPE_TOKEN (a Central Portal user token), curl, jq.

set -euo pipefail

version="${1:?usage: $0 <version>}"
namespace="org.swift.swiftjava"
staging_api="https://ossrh-staging-api.central.sonatype.com"
portal_api="https://central.sonatype.com/api/v1/publisher"

token="$(printf '%s:%s' "${SONATYPE_USER:?}" "${SONATYPE_TOKEN:?}" | base64 | tr -d '\n')"
if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
  echo "::add-mask::$token"
fi

api() {
  curl --fail-with-body --silent --show-error --retry 5 -H "Authorization: Bearer $token" "$@"
}

repositories="$(api "$staging_api/manual/search/repositories?ip=any")"
dropped=0
while IFS=$'\t' read -r key id; do
  status="$(api -X POST "$portal_api/status?id=$id")"
  if ! jq -e --arg prefix "pkg:maven/$namespace/" --arg suffix "@$version" \
    '(.purls // []) | any(startswith($prefix) and endswith($suffix))' <<< "$status" > /dev/null; then
    continue
  fi
  state="$(jq -r '.deploymentState' <<< "$status")"
  case "$state" in
    VALIDATED | FAILED)
      api -X DELETE "$portal_api/deployment/$id"
      echo "Dropped Central Portal deployment $id of $version ($state)"
      dropped=$((dropped + 1))
      if api -X DELETE "$staging_api/manual/drop/repository/$key"; then
        echo "Dropped staging repository $key"
      else
        echo "::warning::Could not drop staging repository $key, the Portal deployment is dropped"
      fi
      ;;
    *)
      echo "::error::Deployment $id of $version is $state, not dropping it"
      exit 1
      ;;
  esac
done < <(jq -r '.repositories[] | select(.portal_deployment_id != null) | [.key, .portal_deployment_id] | @tsv' <<< "$repositories")

if ((dropped == 0)); then
  echo "::error::Found no validated deployment of $version under $namespace to drop"
  exit 1
fi
echo "::notice::Dropped $dropped deployment(s) of $version, nothing was published"
