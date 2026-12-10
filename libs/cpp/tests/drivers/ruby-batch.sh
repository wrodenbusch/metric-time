#!/bin/sh
# Ruby library (libs/ruby) in the official ruby:3.3 image.
root=$(cd "$(dirname "$0")/../../../.." && pwd)
exec docker run --rm -i --name "emt-cc-ruby-$$" -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -v "$root":/w:ro -w /w ruby:3.3 ruby libs/cpp/tests/drivers/ruby-batch.rb
