#!/usr/bin/env bats

# Bats is a testing framework for Bash
# Documentation https://bats-core.readthedocs.io/en/stable/
# Bats libraries documentation https://github.com/ztombol/bats-docs

# For local tests, install bats-core, bats-assert, bats-file, bats-support
# And run this in the add-on root directory:
# bats ./tests/test.bats
# To exclude release tests:
# bats ./tests/test.bats --filter-tags '!release'
# For debugging:
# bats ./tests/test.bats --show-output-of-passing-tests --verbose-run --print-output-on-failure

setup() {
  set -eu -o pipefail

  # Override this variable for your add-on:
  export GITHUB_REPO=aneufeld23/ddev-of-sw

  TEST_BREW_PREFIX="$(brew --prefix 2>/dev/null || true)"
  export BATS_LIB_PATH="${BATS_LIB_PATH}:${TEST_BREW_PREFIX}/lib:/usr/lib/bats"
  bats_load_library bats-assert
  bats_load_library bats-file
  bats_load_library bats-support

  export DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." >/dev/null 2>&1 && pwd)"
  export PROJNAME="test-$(basename "${GITHUB_REPO}")"
  mkdir -p "${HOME}/tmp"
  export TESTDIR="$(mktemp -d "${HOME}/tmp/${PROJNAME}.XXXXXX")"
  export DDEV_NONINTERACTIVE=true
  export DDEV_NO_INSTRUMENTATION=true
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1 || true
  cd "${TESTDIR}"
  run ddev config --project-name="${PROJNAME}" --project-tld=ddev.site
  assert_success
  run ddev start -y
  assert_success
}

health_checks() {
  # Verify project files were installed
  assert_file_exist ".ddev/.env.adminer"
  assert_file_exist ".ddev/config.watch.yaml"
  assert_file_exist ".ddev/mysql/my.cnf"
  assert_file_exist ".ddev/php/shopware.ini"
  assert_file_exist ".ddev/web-build/Dockerfile.shopware-cli"
  assert_file_exist ".ddev/commands/.gitattributes"
  assert_file_exist ".ddev/commands/web/sw"
  assert_file_exist ".ddev/commands/host/hip"
  assert_file_exist ".ddev/commands/host/e2e"

  # Verify #ddev-generated marker in .env.adminer
  run grep -q '#ddev-generated' .ddev/.env.adminer
  assert_success
  run grep -q 'STOREFRONT_SKIP_SSL_CERT=true' .ddev/config.watch.yaml
  assert_success
  run grep -q 'https_port: 9997' .ddev/config.watch.yaml
  assert_success
  run grep -q 'external-url' .ddev/commands/web/ip
  assert_success
  run grep -q '#ddev-generated' .ddev/web-build/Dockerfile.shopware-cli
  assert_success
  run grep -q 'shopware/shopware-cli:bin' .ddev/web-build/Dockerfile.shopware-cli
  assert_success

  # Verify shopware-cli is available in the web container
  run ddev exec shopware-cli --version
  assert_success

  # Verify custom commands are present
  run ddev help sw
  assert_success
  run ddev help hip
  assert_success
  run ddev help e2e
  assert_success

  # Ohne shopware-deployer muss e2e mit einem Hinweis abbrechen
  run ddev e2e
  assert_failure
  assert_output --partial "orangefluid/shopware-deployer"
}

teardown() {
  set -eu -o pipefail
  ddev delete -Oy "${PROJNAME}" >/dev/null 2>&1
  # Persist TESTDIR if running inside GitHub Actions. Useful for uploading test result artifacts
  # See example at https://github.com/ddev/github-action-add-on-test#preserving-artifacts
  if [ -n "${GITHUB_ENV:-}" ]; then
    [ -e "${GITHUB_ENV:-}" ] && echo "TESTDIR=${HOME}/tmp/${PROJNAME}" >> "${GITHUB_ENV}"
  else
    [ "${TESTDIR}" != "" ] && rm -rf "${TESTDIR}"
  fi
}

@test "release archive includes commands/.gitattributes" {
  set -eu -o pipefail
  cd "${DIR}"
  run bash -c 'git archive HEAD | tar -t | grep -qx commands/.gitattributes'
  assert_success
}

@test "install from directory" {
  set -eu -o pipefail
  echo "# ddev add-on get ${DIR} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${DIR}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}

# bats test_tags=release
@test "install from release" {
  set -eu -o pipefail
  echo "# ddev add-on get ${GITHUB_REPO} with project ${PROJNAME} in $(pwd)" >&3
  run ddev add-on get "${GITHUB_REPO}"
  assert_success
  run ddev restart -y
  assert_success
  health_checks
}
