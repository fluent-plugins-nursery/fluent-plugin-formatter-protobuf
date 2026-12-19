#!/bin/bash

set -euo pipefail

cd "$(dirname "$0")/../.."

docker run -it --rm \
  -v "${PWD}:/opt/fluent-plugin-formatter-protobuf/" \
  -w '/opt/fluent-plugin-formatter-protobuf/test/integration/' \
  -e OUT_FILE="./out" \
  -p 5170:5170 \
  ruby:3.4 sh -c 'bundle install && bundle exec fluentd -c /opt/fluent-plugin-formatter-protobuf/test/integration/fluent.conf'