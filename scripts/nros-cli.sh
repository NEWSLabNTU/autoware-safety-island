# shellcheck shell=bash
# Which nano-ros CLI the island builds with. Sourced by build.sh, bootstrap
# and the CI lane scripts; `nros_cli_select` sets and exports NROS_CLI, the
# nros binary every later step runs, and puts its directory first on PATH.
#
# It is the prebuilt CLI of the nano-ros release that
# actuation_module/nros-toolchain.toml pins (`version = "..."`), the way the
# nano-ros book pins one (guide/build/install-options.md, "Pinning a
# version"). A missing release is installed with that release's own
# install.sh (`--version <v>`) into $NROS_HOME (default ~/.nros). The
# release's own binary runs, not the launcher, so no dispatch is involved.
#
# modules/nros (the Zephyr module and the CMake road read it) must be the
# release's tagged commit, and actuation_module/west.yml names the same
# commit (LOCKSTEP); any other checkout is refused. The island builds no
# nano-ros CLI from source: work that needs nano-ros past a release waits
# for a release or a dated nightly (`version = "nightly-<date>"`, tag
# nros-nightly-<date>), which pins the same way. nano-ros deletes a nightly
# after about 30 days, so a nightly pin has to move before then.

nros_cli_select() {
  local root="${ROOT_DIR:?ROOT_DIR unset}"
  local nros_repo="${root}/modules/nros"
  local pin="${root}/actuation_module/nros-toolchain.toml"

  local version
  version="$(sed -n 's/^[[:space:]]*version[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "${pin}" 2>/dev/null | head -1)"
  if [ -z "${version}" ]; then
    echo "nros-cli: ${pin} pins no release (version = \"...\")." >&2
    return 1
  fi

  # modules/nros must be the release's commit: a CLI of another version
  # would disagree with the sources the Zephyr module and CMake road read.
  if [ ! -e "${nros_repo}/.git" ]; then
    echo "nros-cli: nano-ros checkout missing at modules/nros (git submodule update --init modules/nros)." >&2
    return 1
  fi
  local tag="nros-${version}" tag_commit head_commit
  tag_commit="$(git -C "${nros_repo}" rev-parse -q --verify "refs/tags/${tag}^{commit}" 2>/dev/null || true)"
  if [ -z "${tag_commit}" ]; then
    # A narrow clone (west, CI) may lack the tag; fetch just that one, from
    # whichever remote the checkout has: `origin` for a submodule clone,
    # `newslab` for .github/scripts/ensure-nros-checkout.sh's.
    local remote
    for remote in $(git -C "${nros_repo}" remote 2>/dev/null); do
      git -C "${nros_repo}" fetch -q --no-tags --force "${remote}" \
        "refs/tags/${tag}:refs/tags/${tag}" 2>/dev/null && break
    done
    tag_commit="$(git -C "${nros_repo}" rev-parse -q --verify "refs/tags/${tag}^{commit}" 2>/dev/null || true)"
  fi
  head_commit="$(git -C "${nros_repo}" rev-parse HEAD 2>/dev/null || true)"
  if [ -z "${tag_commit}" ]; then
    echo "nros-cli: no tag ${tag} in modules/nros (and none on its remotes)." >&2
    return 1
  fi
  if [ "${tag_commit}" != "${head_commit}" ]; then
    echo "nros-cli: modules/nros is ${head_commit:-missing}, not release ${tag} (${tag_commit})." >&2
    echo "  Move the submodule and actuation_module/west.yml to the tag (LOCKSTEP)." >&2
    return 1
  fi

  local home="${NROS_HOME:-${HOME}/.nros}"
  NROS_CLI="${home}/sdk/nros/${version}/bin/nros"
  if [ ! -x "${NROS_CLI}" ]; then
    echo "nros-cli: installing nano-ros ${version} into ${home}"
    NROS_HOME="${home}" sh "${nros_repo}/scripts/install.sh" --version "${version}"
  fi
  if [ ! -x "${NROS_CLI}" ]; then
    echo "nros-cli: nano-ros ${version} is not at ${NROS_CLI} after its install." >&2
    return 1
  fi
  export NROS_CLI
  export PATH="$(dirname "${NROS_CLI}"):${PATH}"
  echo "nros-cli: release CLI ${NROS_CLI}"
}
