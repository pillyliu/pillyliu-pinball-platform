#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

DEFAULT_PINPROF_SITE_SOURCE_DIR=""
DEFAULT_PINPROF_SITE_REMOTE_ROOT=""
if [[ -d "${ROOT_DIR}/../PinProf.com" ]]; then
  DEFAULT_PINPROF_SITE_SOURCE_DIR="${ROOT_DIR}/../PinProf.com"
  DEFAULT_PINPROF_SITE_REMOTE_ROOT="/home/pillyliu/pinprof.com"
fi

source "${ROOT_DIR}/tools/pinprof-hosting-config.sh"
PINPROF_ADMIN_SOURCE_ROOT="${PINPROF_ADMIN_SOURCE_ROOT:-$ROOT_DIR/../PinProf Admin}"
PINPROF_ADMIN_WORKSPACE_ROOT="${PINPROF_ADMIN_WORKSPACE_ROOT:-$PINPROF_ADMIN_SOURCE_ROOT/workspace}"
PINPROF_ADMIN_SOURCE_DATA_DIR="${PINPROF_ADMIN_SOURCE_DATA_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/data/source}"
PINPROF_ADMIN_PUBLISHED_DATA_DIR="${PINPROF_ADMIN_PUBLISHED_DATA_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/data/published}"
PINPROF_ADMIN_DB_DIR="${PINPROF_ADMIN_DB_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/db}"
PINPROF_ADMIN_PLAYFIELDS_DIR="${PINPROF_ADMIN_PLAYFIELDS_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/assets/playfields}"
PINPROF_ADMIN_BACKGLASSES_DIR="${PINPROF_ADMIN_BACKGLASSES_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/assets/backglasses}"
PINPROF_ADMIN_RULESHEETS_DIR="${PINPROF_ADMIN_RULESHEETS_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/assets/rulesheets}"
PINPROF_ADMIN_GAMEINFO_DIR="${PINPROF_ADMIN_GAMEINFO_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/assets/gameinfo}"
PINPROF_ADMIN_FIELD_GUIDE_DIR="${PINPROF_ADMIN_FIELD_GUIDE_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/field-guide}"
PINPROF_ADMIN_MANIFESTS_DIR="${PINPROF_ADMIN_MANIFESTS_DIR:-$PINPROF_ADMIN_WORKSPACE_ROOT/manifests}"
PINPROF_ADMIN_APP_PRELOAD_ROOT="${PINPROF_ADMIN_APP_PRELOAD_ROOT:-$PINPROF_ADMIN_WORKSPACE_ROOT/app-preload}"
PINBALL_API_SOURCE_DIR="${PINBALL_API_SOURCE_DIR:-$ROOT_DIR/shared/pinball-api}"
PINPROF_ADMIN_FRONTEND_DIR="${PINPROF_ADMIN_FRONTEND_DIR:-$PINPROF_ADMIN_SOURCE_ROOT/apps/admin-ui}"
PINPROF_ADMIN_FRONTEND_DIST="${PINPROF_ADMIN_FRONTEND_DIST:-$PINPROF_ADMIN_FRONTEND_DIR/dist}"
PINPROF_ADMIN_SITE_RUNTIME="${PINPROF_ADMIN_SITE_RUNTIME:-$PINPROF_ADMIN_SOURCE_ROOT/apps/admin-site-runtime}"
PINPROF_APP_SOURCE_ROOT="${PINPROF_APP_SOURCE_ROOT:-$ROOT_DIR/../Pinball App}"
PINPROF_APP_SHARED_ASSET_SYNC_SCRIPT="${PINPROF_APP_SHARED_ASSET_SYNC_SCRIPT:-$PINPROF_APP_SOURCE_ROOT/scripts/sync_shared_app_assets.sh}"
IOS_APP_ROOT="${IOS_APP_ROOT:-$PINPROF_APP_SOURCE_ROOT/Pinball App 2/Pinball App 2}"
IOS_PINBALL_PRELOAD_BUNDLE_DIR="${IOS_PINBALL_PRELOAD_BUNDLE_DIR:-$IOS_APP_ROOT/PinballPreload.bundle}"
ANDROID_APP_ROOT="${ANDROID_APP_ROOT:-$PINPROF_APP_SOURCE_ROOT/Pinball App Android/app/src/main}"
ANDROID_PINBALL_PRELOAD_ASSETS_DIR="${ANDROID_PINBALL_PRELOAD_ASSETS_DIR:-$ANDROID_APP_ROOT/assets/pinprof-preload}"
PINPROF_SITE_SOURCE_DIR="${PINPROF_SITE_SOURCE_DIR:-$DEFAULT_PINPROF_SITE_SOURCE_DIR}"
PINPROF_SITE_REMOTE_ROOT="${PINPROF_SITE_REMOTE_ROOT:-$DEFAULT_PINPROF_SITE_REMOTE_ROOT}"
PINPROF_ADMIN_REBUILD_SHARED_PAYLOAD_SCRIPT="${PINPROF_ADMIN_REBUILD_SHARED_PAYLOAD_SCRIPT:-$PINPROF_ADMIN_SOURCE_ROOT/scripts/publish/rebuild-shared-pinball-payload.sh}"
PINBALL_REMOTE_PROTECTED_PATHS="${PINBALL_REMOTE_PROTECTED_PATHS:-}"
PINTIPS_CONTRACT_CHECK_SCRIPT="${PINTIPS_CONTRACT_CHECK_SCRIPT:-$ROOT_DIR/tools/validate-pintips-contract.mjs}"
PINBALL_STAGE_DIR=""
PINBALL_API_STAGE_DIR=""
PINPROF_ADMIN_STAGE_DIR=""
PINPROF_SITE_STAGE_DIR=""

WEBSITE_MANIFESTS="${PINPROF_ADMIN_WORKSPACE_ROOT}/cache/website-public-inventory"
save_website_inventory() {
  if [[ "$DRY_RUN" -eq 0 ]]; then
    mkdir -p "${WEBSITE_MANIFESTS}"
    for name in cache-manifest.json cache-update-log.json; do
      cp "${PINBALL_STAGE_DIR}/pinball/${name}" "${WEBSITE_MANIFESTS}/${name}.$$"
      mv "${WEBSITE_MANIFESTS}/${name}.$$" "${WEBSITE_MANIFESTS}/${name}"
    done
  fi
}

DRY_RUN=0
SKIP_BUILD=0
SKIP_R2=0
DATA_ONLY=0

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --skip-build) SKIP_BUILD=1 ;;
    --skip-r2) SKIP_R2=1 ;;
    --data-only) DATA_ONLY=1 ;;
    *)
      echo "Unknown option: $arg"
      echo "Usage: ./deploy.sh [--dry-run] [--skip-build] [--skip-r2] [--data-only]"
      exit 1
      ;;
  esac
done

cleanup() {
  if [[ -n "${PINBALL_STAGE_DIR}" && -d "${PINBALL_STAGE_DIR}" ]]; then
    rm -rf "${PINBALL_STAGE_DIR}"
  fi
  if [[ -n "${PINBALL_API_STAGE_DIR}" && -d "${PINBALL_API_STAGE_DIR}" ]]; then
    rm -rf "${PINBALL_API_STAGE_DIR}"
  fi
  if [[ -n "${PINPROF_ADMIN_STAGE_DIR}" && -d "${PINPROF_ADMIN_STAGE_DIR}" ]]; then
    rm -rf "${PINPROF_ADMIN_STAGE_DIR}"
  fi
  if [[ -n "${PINPROF_SITE_STAGE_DIR}" && -d "${PINPROF_SITE_STAGE_DIR}" ]]; then
    rm -rf "${PINPROF_SITE_STAGE_DIR}"
  fi
}
trap cleanup EXIT

stage_copy_tree() {
  local source_dir="$1"
  local target_dir="$2"
  mkdir -p "${target_dir}"
  rsync -a "${source_dir}/" "${target_dir}/"
}

stage_copy_file() {
  local source_path="$1"
  local target_path="$2"
  mkdir -p "$(dirname "${target_path}")"
  rsync -a "${source_path}" "${target_path}"
}

stage_merge_tree() {
  local source_dir="$1"
  local target_dir="$2"
  shift 2
  if [[ ! -d "${source_dir}" ]]; then
    echo "Missing deploy source directory: ${source_dir}" >&2
    exit 1
  fi
  mkdir -p "${target_dir}"
  rsync -a "$@" "${source_dir}/" "${target_dir}/"
}

stage_playfield_publish_set() {
  local source_dir="$1"
  local target_dir="$2"
  python3 "${PINPROF_ADMIN_SOURCE_ROOT}/scripts/publish/stage_artwork_delivery.py" \
    --kind playfield --source "${source_dir}" --destination "${target_dir}" \
    --manifest "${PINPROF_ADMIN_PUBLISHED_DATA_DIR}/playfield_assets.json"
}

prune_local_pinball_artifacts() {
  local target_dir="$1"
  rm -f \
    "${target_dir}/.DS_Store" \
    "${target_dir}/data/LPL_IFPA_Players_audit.csv" \
    "${target_dir}/data/LPL_IFPA_Players_review.csv" \
    "${target_dir}/data/LPL_IFPA_Players_check.csv" \
    "${target_dir}/data/LPL_IFPA_Players_check.md" \
    "${target_dir}/data/codex_missing_group_fetch_targets.json" \
    "${target_dir}/data/local_asset_intake_report.json" \
    "${target_dir}/data/opdb_catalog_v1.json" \
    "${target_dir}/data/opdb_curated_video_resources_v1.json" \
    "${target_dir}/data/pinball_library.csv" \
    "${target_dir}/data/pinball_library_flat_v1.json" \
    "${target_dir}/data/pinball_library_seed_overrides_v1.json" \
    "${target_dir}/data/pinball_library_v3.json" \
    "${target_dir}/data/pinside_link_audit_report.json" \
    "${target_dir}/data/pinside_resolved_machine_map.final.json" \
    "${target_dir}/data/pinside_resolved_machine_map.json" \
    "${target_dir}/data/pinprof_admin_v1.sqlite" \
    "${target_dir}/data/pinprof_admin_v1.sqlite-shm" \
    "${target_dir}/data/pinprof_admin_v1.sqlite-wal" \
    "${target_dir}/data/venue_metadata_overlays_v1.json" \
    "${target_dir}/data/pinball_library_seed_v1.sqlite" \
    "${target_dir}/data/pinball_library_seed_v1.sqlite-shm" \
    "${target_dir}/data/pinball_library_seed_v1.sqlite-wal"
}

ensure_npm_dependencies() {
  local package_dir="$1"
  local label="$2"
  local lockfile="${package_dir}/package-lock.json"
  local node_modules="${package_dir}/node_modules"

  if [[ ! -f "${package_dir}/package.json" ]]; then
    return
  fi

  if [[ ! -d "${node_modules}" || ( -f "${lockfile}" && "${lockfile}" -nt "${node_modules}" ) ]]; then
    echo "Installing npm dependencies for ${label}..."
    npm ci --prefix "${package_dir}"
  fi
}

ensure_repo_workspace_dependencies() {
  local lockfile="${ROOT_DIR}/package-lock.json"
  local node_modules="${ROOT_DIR}/node_modules"

  if [[ ! -d "${node_modules}" || ( -f "${lockfile}" && "${lockfile}" -nt "${node_modules}" ) ]]; then
    echo "Installing npm workspace dependencies for website repo..."
    npm ci
  fi
}

prepare_build_environment() {
  ensure_repo_workspace_dependencies
  ensure_npm_dependencies "${PINPROF_ADMIN_FRONTEND_DIR}" "pinprof-admin"
}

refresh_pinprof_admin_shared_payload() {
  if [[ ! -d "${PINPROF_ADMIN_SOURCE_ROOT}" ]]; then
    echo "Missing required PinProf Admin source root: ${PINPROF_ADMIN_SOURCE_ROOT}" >&2
    return 1
  fi

  if [[ -f "${PINPROF_ADMIN_REBUILD_SHARED_PAYLOAD_SCRIPT}" ]]; then
    echo "Rebuilding canonical pinball payload from PinProf Admin..."
    bash "${PINPROF_ADMIN_REBUILD_SHARED_PAYLOAD_SCRIPT}"
  else
    echo "Missing required PinProf Admin rebuild script: ${PINPROF_ADMIN_REBUILD_SHARED_PAYLOAD_SCRIPT}" >&2
    return 1
  fi
}

validate_pinprof_pintips_contract() {
  if [[ ! -f "${PINTIPS_CONTRACT_CHECK_SCRIPT}" ]]; then
    echo "Missing PinTips contract checker: ${PINTIPS_CONTRACT_CHECK_SCRIPT}" >&2
    exit 1
  fi
  echo "Validating PinTips V2/legacy compatibility contract..."
  node "${PINTIPS_CONTRACT_CHECK_SCRIPT}" \
    --legacy "${PINPROF_ADMIN_PUBLISHED_DATA_DIR}/pintips.json" \
    --v2 "${PINPROF_ADMIN_PUBLISHED_DATA_DIR}/pintips_v2.json"
}

# macOS openrsync preserves the actual source mode. Normalize only disposable
# public staging copies; rsync applies mode changes along with the transfer.
set_public_stage_modes() {
  local directory="$1"
  find "${directory}" -type d ! -perm 0755 -exec chmod 755 {} +
  find "${directory}" -type f ! -perm 0644 -exec chmod 644 {} +
}

stage_pinball_payload() {
  python3 "${PINPROF_ADMIN_SOURCE_ROOT}/scripts/importers/rulesheet_source_mirrors.py"
  PINBALL_STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pinball-deploy.XXXXXX")"
  mkdir -p "${PINBALL_STAGE_DIR}/pinball"
  mkdir -p \
    "${PINBALL_STAGE_DIR}/pinball/data" \
    "${PINBALL_STAGE_DIR}/pinball/images/playfields" \
    "${PINBALL_STAGE_DIR}/pinball/images/backglasses" \
    "${PINBALL_STAGE_DIR}/pinball/rulesheets" \
    "${PINBALL_STAGE_DIR}/pinball/gameinfo" \
    "${PINBALL_STAGE_DIR}/pinball/field-guide"

  stage_merge_tree \
    "${PINPROF_ADMIN_SOURCE_DATA_DIR}" \
    "${PINBALL_STAGE_DIR}/pinball/data" \
    --exclude='.gitkeep' \
    --exclude='.DS_Store'
  stage_merge_tree \
    "${PINPROF_ADMIN_PUBLISHED_DATA_DIR}" \
    "${PINBALL_STAGE_DIR}/pinball/data" \
    --exclude='.gitkeep' \
    --exclude='.DS_Store'
  stage_playfield_publish_set \
    "${PINPROF_ADMIN_PLAYFIELDS_DIR}" \
    "${PINBALL_STAGE_DIR}/pinball/images/playfields"
  python3 "${PINPROF_ADMIN_SOURCE_ROOT}/scripts/publish/stage_artwork_delivery.py" \
    --source "${PINPROF_ADMIN_BACKGLASSES_DIR}" \
    --destination "${PINBALL_STAGE_DIR}/pinball/images/backglasses" \
    --manifest "${PINPROF_ADMIN_WORKSPACE_ROOT}/data/published/backglass_assets.json"
  stage_merge_tree \
    "${PINPROF_ADMIN_RULESHEETS_DIR}" \
    "${PINBALL_STAGE_DIR}/pinball/rulesheets" \
    --exclude='.gitkeep' \
    --exclude='.DS_Store'
  stage_merge_tree \
    "${PINPROF_ADMIN_GAMEINFO_DIR}" \
    "${PINBALL_STAGE_DIR}/pinball/gameinfo" \
    --exclude='.gitkeep' \
    --exclude='.DS_Store'
  if [[ -d "${PINPROF_ADMIN_WORKSPACE_ROOT}/assets/source-mirrors" ]]; then
    python3 "${PINPROF_ADMIN_SOURCE_ROOT}/scripts/importers/rulesheet_source_mirrors.py" \
      --copy-to "${PINBALL_STAGE_DIR}/pinball"
  fi
  # Field Guide's dedicated publisher validates objects and activates all bases.
  # These two summaries remain in the shared cache index, but the website deploy
  # never transfers or activates Field Guide feeds (including during a full build).
  for summary in release-v1.json visual-manifest-v1.json; do
    stage_copy_file "${PINPROF_ADMIN_FIELD_GUIDE_DIR}/${summary}" \
      "${PINBALL_STAGE_DIR}/pinball/field-guide/${summary}"
  done

  # The website exposes a smaller inventory than the Admin archive.
  # On migration use the last public inventory, preserving its event history.
  for name in cache-manifest.json cache-update-log.json; do
    if [[ -s "${WEBSITE_MANIFESTS}/${name}" ]]; then
      stage_copy_file "${WEBSITE_MANIFESTS}/${name}" "${PINBALL_STAGE_DIR}/pinball/${name}"
    else
      curl -fsSL --retry 2 "${R2_PUBLIC_BASE_URL}/${name}" -o "${PINBALL_STAGE_DIR}/pinball/${name}"
      jq -e '.schemaVersion == 1' "${PINBALL_STAGE_DIR}/pinball/${name}" >/dev/null
    fi
  done

  find "${PINBALL_STAGE_DIR}/pinball" -name '.DS_Store' -delete
  prune_local_pinball_artifacts "${PINBALL_STAGE_DIR}/pinball"

  local required_files=(
    "cache-manifest.json"
    "cache-update-log.json"
    "data/opdb_export.json"
    "data/latest-opdb.json"
    "data/practice_identity_curations_v1.json"
    "data/catalog_facets_v1.json"
    "data/backglass_assets.json"
    "data/default_pm_venue_sources_v1.json"
    "data/rulesheet_assets.json"
    "data/video_assets.json"
    "data/playfield_assets.json"
    "data/gameinfo_assets.json"
    "data/pinside_credit_people_v1.json"
    "data/pinside_game_credits_v1.json"
    "data/venue_layout_assets.json"
    "data/pintips.json"
    "data/pintips_v2.json"
    "field-guide/release-v1.json"
    "field-guide/visual-manifest-v1.json"
    "data/LPL_Targets.csv"
    "data/LPL_IFPA_Players.csv"
    "data/lpl_machine_mappings_v1.json"
    "data/lpl_player_insights_v1.json"
    "data/lpl_targets_resolved_v1.json"
    "data/lpl_targets_resolved_v2.json"
    "data/LPL_Stats.csv"
    "data/LPL_Standings.csv"
    "data/redacted_players.csv"
    "gameinfo/GweeP-Ml9pZ-AOvNL-gameinfo.md"
    "images/playfields/fallback-image-not-available_2048.webp"
  )

  for rel_path in "${required_files[@]}"; do
    if [[ ! -f "${PINBALL_STAGE_DIR}/pinball/${rel_path}" ]]; then
      echo "Missing deploy artifact: /pinball/${rel_path}" >&2
      exit 1
    fi
  done

  python3 "${PINPROF_ADMIN_SOURCE_ROOT}/scripts/publish/filter_public_asset_exclusions.py" \
    "${PINBALL_STAGE_DIR}/pinball"
  PINBALL_MANIFEST_SOURCE_DIR="${PINBALL_STAGE_DIR}/pinball" \
    PINBALL_MANIFEST_SOURCE_LABEL="workspace/pinball" \
    node tools/build-pinball-manifest.mjs
  stage_copy_file "${PINPROF_ADMIN_SOURCE_ROOT}/configs/rulesheet_mirror_headers.htaccess" \
    "${PINBALL_STAGE_DIR}/pinball/source-mirrors/.htaccess"
  stage_copy_file "${PINPROF_ADMIN_SOURCE_ROOT}/configs/rulesheet_mirror_headers.htaccess" \
    "${PINBALL_STAGE_DIR}/pinball/objects/.htaccess"
}

stage_pinball_api_payloads() {
  PINBALL_API_STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pinball-api-deploy.XXXXXX")"
  local pillyliu_api_dir="${PINBALL_API_STAGE_DIR}/pillyliu"
  local pinprof_api_dir="${PINBALL_API_STAGE_DIR}/pinprof"

  mkdir -p "${pillyliu_api_dir}" "${pinprof_api_dir}/_lib"

  stage_copy_file "${PINBALL_API_SOURCE_DIR}/.htaccess" "${pillyliu_api_dir}/.htaccess"
  stage_copy_file "${PINBALL_API_SOURCE_DIR}/rulesheet.php" "${pillyliu_api_dir}/rulesheet.php"

  stage_copy_file "${PINBALL_API_SOURCE_DIR}/.htaccess" "${pinprof_api_dir}/.htaccess"
  stage_copy_file "${PINBALL_API_SOURCE_DIR}/pinball-map.php" "${pinprof_api_dir}/pinball-map.php"
  stage_copy_file "${PINBALL_API_SOURCE_DIR}/recognition-report.php" "${pinprof_api_dir}/recognition-report.php"
  stage_merge_tree \
    "${PINBALL_API_SOURCE_DIR}/_lib" \
    "${pinprof_api_dir}/_lib" \
    --exclude='.DS_Store'

  local required_pillyliu_files=(".htaccess" "rulesheet.php")
  local required_pinprof_files=(".htaccess" "pinball-map.php" "recognition-report.php" "_lib/RecognitionReports.php" "_lib/recognition-report-fields-v1.json" "_lib/.htaccess" "_lib/PinballMapBroker.php")
  local rel_path

  for rel_path in "${required_pillyliu_files[@]}"; do
    if [[ ! -f "${pillyliu_api_dir}/${rel_path}" ]]; then
      echo "Missing pillyliu.com API deploy artifact: /pinball/api/${rel_path}" >&2
      exit 1
    fi
  done

  for rel_path in "${required_pinprof_files[@]}"; do
    if [[ ! -f "${pinprof_api_dir}/${rel_path}" ]]; then
      echo "Missing pinprof.com API deploy artifact: /pinball/api/${rel_path}" >&2
      exit 1
    fi
  done
}

stage_pinprof_admin_payload() {
  local frontend_dist="${PINPROF_ADMIN_FRONTEND_DIST}"
  local site_runtime="${PINPROF_ADMIN_SITE_RUNTIME}"
  if [[ ! -d "${frontend_dist}" ]]; then
    echo "Missing pinprof-admin dist output: ${frontend_dist}" >&2
    exit 1
  fi
  if [[ ! -d "${site_runtime}" ]]; then
    echo "Missing pinprof-admin-site runtime: ${site_runtime}" >&2
    exit 1
  fi

  PINPROF_ADMIN_STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pinprof-admin-deploy.XXXXXX")"
  stage_copy_tree "${frontend_dist}" "${PINPROF_ADMIN_STAGE_DIR}"
  stage_copy_file "${site_runtime}/api.php" "${PINPROF_ADMIN_STAGE_DIR}/api.php"
  stage_copy_file "${site_runtime}/.htaccess" "${PINPROF_ADMIN_STAGE_DIR}/.htaccess"
  mkdir -p "${PINPROF_ADMIN_STAGE_DIR}/lib"
  stage_copy_tree "${site_runtime}/lib" "${PINPROF_ADMIN_STAGE_DIR}/lib"
}

stage_pinprof_site_payload() {
  local site_source_dir="${PINPROF_SITE_SOURCE_DIR}"
  if [[ ! -d "${site_source_dir}" ]]; then
    echo "Missing PinProf.com site source: ${site_source_dir}" >&2
    exit 1
  fi

  # Public book redesign approved for launch on 2026-10-11.
  # Reject a private-preview HTML file accidentally used as public input.
  if grep -Eq '/top-secret/media|href="[^"]*-secret\.html' "${site_source_dir}/index.html"; then
    echo "Refusing to publish HTML that still depends on private preview routes." >&2
    exit 1
  fi

  PINPROF_SITE_STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pinprof-site-deploy.XXXXXX")"
  ensure_npm_dependencies "${site_source_dir}" "pinprof-web"
  rsync -a \
    --exclude='.git' \
    --exclude='.gitignore' \
    --exclude='.playwright-cli' \
    --exclude='.playwright-mcp' \
    --exclude='node_modules' \
    --exclude='.DS_Store' \
    --exclude='README.md' \
    --exclude='package.json' \
    --exclude='package-lock.json' \
    --exclude='docs' \
    --exclude='output' \
    --exclude='/practice' \
    --exclude='pinball' \
    --exclude='scripts' \
    --exclude='/PinProf Logo Upscaled.jpg' \
    --exclude='/practice-*.png' \
    --exclude='/top-secret' \
    --exclude='/homepage.css' \
    --exclude='/homepage.js' \
    --exclude='/gallery.css' \
    --exclude='/gallery.js' \
    --exclude='/assets/homepage' \
    --exclude='/assets/gallery' \
    "${site_source_dir}/" "${PINPROF_SITE_STAGE_DIR}/"

  # The source modules have stable names, while this site caches JS for a year.
  # Bundle the full import graph under content hashes so returning clients update.
  node "${site_source_dir}/scripts/build-app-release.mjs" --stage "${PINPROF_SITE_STAGE_DIR}"

  # PinProf owns its redesigned policy page and shared navigation.
  # Preserve the page copied from the canonical PinProf site source.

}

sync_shared_app_assets_to_local_apps() {
  if [[ ! -d "${PINPROF_APP_SOURCE_ROOT}" ]]; then
    echo "Warning: Pinball App workspace not found, skipping shared app asset sync: ${PINPROF_APP_SOURCE_ROOT}" >&2
    return
  fi

  if [[ ! -f "${PINPROF_APP_SHARED_ASSET_SYNC_SCRIPT}" ]]; then
    return
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "Would sync shared app-owned assets into local iOS/Android app resources."
    return
  fi

  echo "Syncing shared app-owned assets into local app workspaces..."
  bash "${PINPROF_APP_SHARED_ASSET_SYNC_SCRIPT}"
}

sync_mobile_app_preload_to_local_apps() {
  local preload_root="${PINPROF_ADMIN_APP_PRELOAD_ROOT}"
  local preload_pinball_dir="${preload_root}/pinball"
  local preload_manifest_path="${preload_root}/preload-manifest.json"

  if [[ ! -d "${PINPROF_APP_SOURCE_ROOT}" ]]; then
    echo "Warning: Pinball App workspace not found, skipping local app preload sync: ${PINPROF_APP_SOURCE_ROOT}" >&2
    return
  fi

  if [[ ! -d "${preload_pinball_dir}" || ! -f "${preload_manifest_path}" ]]; then
    echo "Missing PinProf Admin mobile app preload output under ${preload_root}" >&2
    exit 1
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "Would sync mobile app preload bundle into local iOS/Android app resources."
    return
  fi

  echo "Syncing curated mobile app preload into local app workspaces..."

  mkdir -p "${IOS_PINBALL_PRELOAD_BUNDLE_DIR}/pinball"
  rsync -a --delete "${preload_pinball_dir}/" "${IOS_PINBALL_PRELOAD_BUNDLE_DIR}/pinball/"
  rsync -a "${preload_manifest_path}" "${IOS_PINBALL_PRELOAD_BUNDLE_DIR}/preload-manifest.json"

  mkdir -p "${ANDROID_PINBALL_PRELOAD_ASSETS_DIR}/pinball"
  rsync -a --delete "${preload_pinball_dir}/" "${ANDROID_PINBALL_PRELOAD_ASSETS_DIR}/pinball/"
  rsync -a "${preload_manifest_path}" "${ANDROID_PINBALL_PRELOAD_ASSETS_DIR}/preload-manifest.json"
}

ensure_r2_ready() {
  if [[ "$SKIP_R2" -eq 1 ]]; then
    return
  fi
  if ! command -v "${RCLONE_BIN}" >/dev/null 2>&1; then
    echo "Missing rclone executable: ${RCLONE_BIN}" >&2
    echo "Install rclone or rerun explicitly with --skip-r2 for an emergency KnownHost-only deploy." >&2
    exit 1
  fi
  if ! "${RCLONE_BIN}" listremotes | grep -Fxq "${R2_RCLONE_REMOTE}:"; then
    echo "Missing rclone remote: ${R2_RCLONE_REMOTE}:" >&2
    echo "Configure a bucket-scoped Cloudflare R2 remote before deploying." >&2
    exit 1
  fi
  if ! "${RCLONE_BIN}" lsf "${R2_RCLONE_REMOTE}:${R2_BUCKET}" --max-depth 1 >/dev/null; then
    echo "Unable to access R2 bucket ${R2_BUCKET} through ${R2_RCLONE_REMOTE}:" >&2
    exit 1
  fi
}

publish_pinball_to_r2() {
  if [[ "$SKIP_R2" -eq 1 ]]; then
    echo "Skipping R2 mirror because --skip-r2 was requested."
    return
  fi

  local source_dir="${PINBALL_STAGE_DIR}/pinball"
  local remote_path="${R2_RCLONE_REMOTE}:${R2_BUCKET}/${R2_PINBALL_PREFIX}"
  # Avoid timestamp-only S3 copies that can discard existing HTTP cache metadata.
  local transfer_options=(
    -v --no-update-modtime
    --checksum
    --fast-list
    --transfers 8
    --checkers 16
    --s3-no-check-bucket
  )
  local static_filters=(
    --exclude '**/.htaccess'
    --exclude '/api/**'
    --exclude '/cache-manifest.json'
    --exclude '/cache-update-log.json'
    --exclude '/objects/**'
  )
  # Full frontend deployment must also preserve validated Field Guide activation.
  static_filters+=(--exclude '/field-guide/**')

  if [[ -d "${source_dir}/api" ]]; then
    echo "Refusing R2 publish because the static stage contains api/." >&2
    exit 1
  fi
  if rg -q '"/pinball/api/' "${source_dir}/cache-manifest.json"; then
    echo "Refusing R2 publish because cache-manifest.json contains /pinball/api/." >&2
    exit 1
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    transfer_options+=(--dry-run)
  fi
  if [[ "$R2_FORCE_UPLOAD" -eq 1 ]]; then
    echo "Forcing R2 object uploads to refresh HTTP metadata."
    transfer_options+=(--ignore-times)
  fi

  echo "Publishing static pinball objects to R2 (${remote_path})..."
  # Older deploys copied local IFPA review records; remove only those named files.
  "${RCLONE_BIN}" delete "${remote_path}/data/" \
    "${transfer_options[@]}" \
    --max-depth 1 \
    --include '/LPL_IFPA_Players_audit.csv' \
    --include '/LPL_IFPA_Players_review.csv' \
    --include '/LPL_IFPA_Players_check.csv' \
    --include '/LPL_IFPA_Players_check.md'
  "${RCLONE_BIN}" copy \
    "${source_dir}/" \
    "${remote_path}/" \
    "${transfer_options[@]}" \
    --header-upload "Cache-Control: ${R2_CACHE_CONTROL}" \
    "${static_filters[@]}"

  if [[ -d "${source_dir}/objects" ]]; then
    echo "Publishing content-addressed pinball objects with immutable cache headers..."
    "${RCLONE_BIN}" copy \
      "${source_dir}/objects/" \
      "${remote_path}/objects/" \
      "${transfer_options[@]}" \
      --exclude '**/.htaccess' \
      --header-upload "Cache-Control: ${R2_IMMUTABLE_CACHE_CONTROL}"
  fi

  # Preserve no-transform on provenance-locked HTML. Repair a metadata-only
  # difference individually instead of forcing every HTML object to upload.
  local folder policy file relative target metadata
  for folder in source-mirrors objects; do
    [[ -d "${source_dir}/${folder}" ]] || continue
    policy="${R2_CACHE_CONTROL}, no-transform"
    if [[ "$folder" == objects ]]; then policy="${R2_IMMUTABLE_CACHE_CONTROL}, no-transform"; fi
    while IFS= read -r -d '' file; do
      relative="${file#"${source_dir}/"}"
      target="${remote_path}/${relative}"
      "${RCLONE_BIN}" copyto "$file" "$target" "${transfer_options[@]}" --header-upload "Cache-Control: ${policy}"
      if [[ "$DRY_RUN" -eq 0 ]]; then
        metadata="$("${RCLONE_BIN}" lsjson --stat --metadata "$target")"
        if ! jq -e --arg policy "$policy" '.Metadata["cache-control"] == $policy' <<<"$metadata" >/dev/null; then
          echo "Repairing HTML cache metadata: ${relative}"
          "${RCLONE_BIN}" copyto "$file" "$target" "${transfer_options[@]}" --ignore-times --header-upload "Cache-Control: ${policy}"
          "${RCLONE_BIN}" lsjson --stat --metadata "$target" | jq -e --arg policy "$policy" '.Metadata["cache-control"] == $policy' >/dev/null
        fi
      fi
    done < <(find "${source_dir}/${folder}" -type f -name '*.html' -print0)
  done

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "R2 dry run complete; verification and manifest publication were not performed."
    return
  fi

  echo "Checking R2 static-object parity before publishing manifests..."
  "${RCLONE_BIN}" check \
    "${source_dir}/" \
    "${remote_path}/" \
    --one-way \
    --checkers 16 \
    "${static_filters[@]}"

  if [[ -d "${source_dir}/objects" ]]; then
    "${RCLONE_BIN}" check \
      "${source_dir}/objects/" \
      "${remote_path}/objects/" \
      --one-way \
      --exclude '**/.htaccess' \
      --checkers 16
  fi

  # Keep the previous origin manifest live until the public display URLs match.
  # A retry after a failed purge or hash check therefore verifies the same delta.
  local previous_manifest="${PINBALL_STAGE_DIR}/previous-r2-cache-manifest.json"
  local existing_manifest
  existing_manifest="$("${RCLONE_BIN}" lsf "${remote_path}/" --max-depth 1 --files-only --include '/cache-manifest.json')"
  if [[ -n "$existing_manifest" ]]; then
    "${RCLONE_BIN}" cat "${remote_path}/cache-manifest.json" > "$previous_manifest"
  else
    printf '%s\n' '{"files":{}}' > "$previous_manifest"
  fi
  python3 "${ROOT_DIR}/tools/refresh-backglass-cache.py" \
    "$source_dir" "$previous_manifest" "${R2_PUBLIC_BASE_URL}" "${R2_CLOUDFLARE_ZONE:-pinprof.com}"

  echo "Publishing R2 update log..."
  "${RCLONE_BIN}" copyto \
    "${source_dir}/cache-update-log.json" \
    "${remote_path}/cache-update-log.json" \
    "${transfer_options[@]}" \
    --header-upload "Cache-Control: ${R2_MANIFEST_CACHE_CONTROL}"

  echo "Publishing R2 cache manifest last..."
  "${RCLONE_BIN}" copyto \
    "${source_dir}/cache-manifest.json" \
    "${remote_path}/cache-manifest.json" \
    "${transfer_options[@]}" \
    --header-upload "Cache-Control: ${R2_MANIFEST_CACHE_CONTROL}"

  "${RCLONE_BIN}" check \
    "${source_dir}/" \
    "${remote_path}/" \
    --one-way \
    --checkers 4 \
    --include '/cache-manifest.json' \
    --include '/cache-update-log.json'

  local unexpected_api_objects
  unexpected_api_objects="$("${RCLONE_BIN}" lsf \
    "${remote_path}/" \
    --recursive \
    --files-only \
    --include '/api/**')"
  if [[ -n "${unexpected_api_objects}" ]]; then
    echo "R2 API exclusion check failed; unexpected api/** objects exist:" >&2
    printf '%s\n' "${unexpected_api_objects}" >&2
    exit 1
  fi

  local public_path public_headers
  for public_path in \
    "data/opdb_export.json" \
    "data/latest-opdb.json" \
    "images/playfields/fallback-image-not-available_2048.webp"
  do
    public_headers="$(curl --fail --silent --show-error --head \
      "${R2_PUBLIC_BASE_URL}/${public_path}?pinprof_deploy_check=$(date +%s)")"
    if ! printf '%s\n' "${public_headers}" \
      | tr -d '\r' \
      | grep -Fqi "cache-control: ${R2_CACHE_CONTROL}"
    then
      echo "R2 cache-header check failed for ${public_path}; expected ${R2_CACHE_CONTROL}." >&2
      exit 1
    fi
  done

  public_headers="$(curl --fail --silent --show-error --head \
    "${R2_PUBLIC_BASE_URL}/cache-manifest.json?pinprof_deploy_check=$(date +%s)")"
  if ! printf '%s\n' "${public_headers}" \
    | tr -d '\r' \
    | grep -Fqi "cache-control: ${R2_MANIFEST_CACHE_CONTROL}"
  then
    echo "R2 cache-header check failed for cache-manifest.json; expected ${R2_MANIFEST_CACHE_CONTROL}." >&2
    exit 1
  fi

  local immutable_public_path
  immutable_public_path="$(node -e '
    const fs = require("node:fs");
    const manifest = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    const file = manifest.cohorts?.catalogContent?.files?.[0];
    if (!file?.contentPath) process.exit(1);
    process.stdout.write(file.contentPath.replace(/^\/pinball\//, ""));
  ' "${source_dir}/cache-manifest.json")"
  public_headers="$(curl --fail --silent --show-error --head \
    "${R2_PUBLIC_BASE_URL}/${immutable_public_path}?pinprof_deploy_check=$(date +%s)")"
  if ! printf '%s\n' "${public_headers}" \
    | tr -d '\r' \
    | grep -Fqi "cache-control: ${R2_IMMUTABLE_CACHE_CONTROL}"
  then
    echo "R2 immutable cache-header check failed for ${immutable_public_path}." >&2
    exit 1
  fi

  local api_status
  api_status="$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' "${R2_PUBLIC_BASE_URL}/api/rulesheet.php")"
  if [[ "${api_status}" != "404" ]]; then
    echo "R2 API exclusion check failed: expected 404, received ${api_status}." >&2
    exit 1
  fi
}

expect_http_status() {
  local expected="$1"
  local url="$2"
  local method="${3:-GET}"
  local actual
  actual="$(curl --silent --show-error --request "${method}" --output /dev/null --write-out '%{http_code}' "${url}")"
  if [[ "${actual}" != "${expected}" ]]; then
    echo "Unexpected HTTP status for ${url}: expected ${expected}, received ${actual}." >&2
    exit 1
  fi
}

verify_pinball_api_topology() {
  echo "Verifying domain-specific PinProf API topology..."
  expect_http_status 400 "https://pillyliu.com/pinball/api/rulesheet.php"
  expect_http_status 404 "https://pillyliu.com/pinball/api/pinball-map.php"
  expect_http_status 404 "https://pinprof.com/pinball/api/rulesheet.php"
  expect_http_status 405 "https://pinprof.com/pinball/api/pinball-map.php"

  local surface response
  for surface in pinprof-vision-ios pinprof-vision-android; do
    response="$(curl --fail --silent --show-error \
      --header 'Accept: application/json' \
      --header 'Content-Type: application/json' \
      --data "{\"schemaVersion\":1,\"action\":\"vision_nearby\",\"input\":{\"latitude\":42,\"longitude\":-83,\"horizontalAccuracyMeters\":151},\"client\":{\"surface\":\"${surface}\"}}" \
      'https://pinprof.com/pinball/api/pinball-map.php')"
    node -e '
      const payload = JSON.parse(process.argv[1]);
      if (payload?.data?.status !== "location_accuracy_insufficient") process.exit(1);
    ' "${response}" || {
      echo "Broker canary failed for ${surface}." >&2
      exit 1
    }
  done
}

if [[ "${SSH_AUTH_MODE}" == "password" ]]; then
  RSYNC_SSH="ssh -p ${SSH_PORT} -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive"
else
  RSYNC_SSH="ssh -p ${SSH_PORT} -i ${SSH_KEY}"
fi
# Fresh staging timestamps do not identify public content. A changed file
# receives its transfer time; an identical remote file keeps its existing time.
RSYNC_OPTS=(-avz --no-times --itemize-changes --checksum --delete -e "$RSYNC_SSH")
if [[ "$DRY_RUN" -eq 1 ]]; then
  RSYNC_OPTS+=(--dry-run)
fi
# Pinball is staged into a fresh temp dir, so use content checks to avoid reuploading unchanged files.
# Protected paths stay on the remote host even after we stop staging them locally.
PINBALL_RSYNC_OPTS=("${RSYNC_OPTS[@]}" --checksum)
if [[ -n "${PINBALL_REMOTE_PROTECTED_PATHS}" ]]; then
  PINBALL_REMOTE_PROTECTED_PATH_ARRAY=()
  IFS=',' read -r -a PINBALL_REMOTE_PROTECTED_PATH_ARRAY <<< "${PINBALL_REMOTE_PROTECTED_PATHS}"
  for rel_path in "${PINBALL_REMOTE_PROTECTED_PATH_ARRAY[@]}"; do
    rel_path="${rel_path#"${rel_path%%[![:space:]]*}"}"
    rel_path="${rel_path%"${rel_path##*[![:space:]]}"}"
    if [[ -z "${rel_path}" ]]; then
      continue
    fi
    rel_path="${rel_path#/}"
    PINBALL_RSYNC_OPTS+=(--filter="P /${rel_path}")
  done
fi
PINBALL_STATIC_RSYNC_OPTS=(
  "${PINBALL_RSYNC_OPTS[@]}"
  --filter='P /api/***'
  --filter='P /objects/***'
  --filter='P /field-guide/***'
  --exclude='/field-guide/***'
)
PINBALL_API_RSYNC_OPTS=("${RSYNC_OPTS[@]}" --checksum)

REMOTE="${SSH_USER_HOST}:${REMOTE_ROOT}"

echo "Deploy target: ${SSH_USER_HOST}:${REMOTE_ROOT}"
echo "SSH auth mode: ${SSH_AUTH_MODE}"
if [[ "${SSH_AUTH_MODE}" != "password" ]]; then
  echo "SSH key: ${SSH_KEY}"
fi
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "Mode: DRY RUN"
fi
if [[ -n "${PINPROF_SITE_SOURCE_DIR}" && -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
  echo "PinProf.com target: ${SSH_USER_HOST}:${PINPROF_SITE_REMOTE_ROOT}"
elif [[ -n "${PINPROF_SITE_SOURCE_DIR}" || -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
  echo "PinProf.com deploy disabled: set both PINPROF_SITE_SOURCE_DIR and PINPROF_SITE_REMOTE_ROOT."
fi
if [[ "$SKIP_R2" -eq 0 ]]; then
  echo "R2 mirror target: ${R2_RCLONE_REMOTE}:${R2_BUCKET}/${R2_PINBALL_PREFIX}"
fi

ensure_r2_ready

if [[ "$SKIP_BUILD" -eq 0 ]]; then
  refresh_pinprof_admin_shared_payload
else
  echo "Skipping canonical pinball payload refresh because --skip-build was requested."
fi

validate_pinprof_pintips_contract
sync_shared_app_assets_to_local_apps
sync_mobile_app_preload_to_local_apps

if [[ "$DATA_ONLY" -eq 1 ]]; then
  stage_pinball_payload
  set_public_stage_modes "${PINBALL_STAGE_DIR}/pinball"
  DATA_RSYNC_OPTS=("${PINBALL_STATIC_RSYNC_OPTS[@]}"
    --filter='P /field-guide/***' --exclude='/field-guide/***')
  echo "Publishing shared pinball data; website pages and Field Guide pointers are unchanged..."
  rsync "${DATA_RSYNC_OPTS[@]}" "${PINBALL_STAGE_DIR}/pinball/" "${REMOTE}/pinball/"
  if [[ -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
    rsync "${DATA_RSYNC_OPTS[@]}" "${PINBALL_STAGE_DIR}/pinball/" "${SSH_USER_HOST}:${PINPROF_SITE_REMOTE_ROOT}/pinball/"
  fi
  publish_pinball_to_r2
  if [[ "$DRY_RUN" -eq 0 ]]; then
    PINTIPS_REMOTE_ARGS=(--base-url "https://pillyliu.com")
    if [[ -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
      PINTIPS_REMOTE_ARGS+=(--base-url "https://pinprof.com")
    fi
    node "${PINTIPS_CONTRACT_CHECK_SCRIPT}" "${PINTIPS_REMOTE_ARGS[@]}"
  fi
  save_website_inventory
  echo "Shared data deployment complete."
  exit 0
fi

if [[ "$SKIP_BUILD" -eq 0 ]]; then
  prepare_build_environment

  echo "Running app builds + smoke..."
  python3 tools/frontend-build-cache.py "${PINPROF_ADMIN_FRONTEND_DIR}" "${PINPROF_ADMIN_WORKSPACE_ROOT}/cache/frontend-builds"
  npm run check:smoke
fi

stage_pinball_payload
stage_pinball_api_payloads
stage_pinprof_admin_payload
set_public_stage_modes "${PINBALL_STAGE_DIR}/pinball"
set_public_stage_modes "${PINBALL_API_STAGE_DIR}/pillyliu"
set_public_stage_modes "${PINBALL_API_STAGE_DIR}/pinprof"
set_public_stage_modes "${PINPROF_ADMIN_STAGE_DIR}"
if [[ -n "${PINPROF_SITE_SOURCE_DIR}" && -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
  stage_pinprof_site_payload
  set_public_stage_modes "${PINPROF_SITE_STAGE_DIR}"
fi

echo "Deploying landing..."
rsync "${RSYNC_OPTS[@]}" pillyliu-landing/dist/assets/ "${REMOTE}/assets/"
rsync "${RSYNC_OPTS[@]}" pillyliu-landing/dist/privacy/ "${REMOTE}/privacy/"
for file in \
  .htaccess \
  index.html \
  favicon.ico \
  favicon-16x16.png \
  favicon-32x32.png \
  apple-touch-icon.png \
  android-chrome-192x192.png \
  android-chrome-512x512.png \
  site.webmanifest \
  peter-pinball.jpg
do
  if [[ -f "pillyliu-landing/dist/${file}" ]]; then
    rsync "${RSYNC_OPTS[@]}" "pillyliu-landing/dist/${file}" "${REMOTE}/${file}"
  fi
done

echo "Deploying canonical pinball data..."
rsync "${PINBALL_STATIC_RSYNC_OPTS[@]}" "${PINBALL_STAGE_DIR}/pinball/" "${REMOTE}/pinball/"
echo "Deploying pillyliu.com rulesheet API..."
rsync "${PINBALL_API_RSYNC_OPTS[@]}" "${PINBALL_API_STAGE_DIR}/pillyliu/" "${REMOTE}/pinball/api/"
echo "Deploying apps..."
rsync "${RSYNC_OPTS[@]}" --exclude='pinball/' lpl-library/dist/ "${REMOTE}/lpl-library/"
rsync "${RSYNC_OPTS[@]}" --exclude='pinball/' lpl-stats/dist/ "${REMOTE}/lpl-stats/"
rsync "${RSYNC_OPTS[@]}" --exclude='pinball/' lpl-standings/dist/ "${REMOTE}/lpl-standings/"
rsync "${RSYNC_OPTS[@]}" --exclude='pinball/' lpl-targets/dist/ "${REMOTE}/lpl-targets/"
rsync "${RSYNC_OPTS[@]}" --exclude='config.php' "${PINPROF_ADMIN_STAGE_DIR}/" "${REMOTE}/pinprof-admin/"
if [[ -n "${PINPROF_SITE_STAGE_DIR}" && -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
  echo "Deploying PinProf.com..."
  rsync "${RSYNC_OPTS[@]}" --filter='P .well-known/' --filter='P pinball/' --filter='P /top-secret/***' "${PINPROF_SITE_STAGE_DIR}/" "${SSH_USER_HOST}:${PINPROF_SITE_REMOTE_ROOT}/"
  echo "Mirroring canonical pinball data to PinProf.com..."
  rsync "${PINBALL_STATIC_RSYNC_OPTS[@]}" "${PINBALL_STAGE_DIR}/pinball/" "${SSH_USER_HOST}:${PINPROF_SITE_REMOTE_ROOT}/pinball/"
  echo "Deploying pinprof.com Pinball Map broker API..."
  rsync "${PINBALL_API_RSYNC_OPTS[@]}" "${PINBALL_API_STAGE_DIR}/pinprof/" "${SSH_USER_HOST}:${PINPROF_SITE_REMOTE_ROOT}/pinball/api/"
fi

publish_pinball_to_r2

if [[ "$DRY_RUN" -eq 0 ]]; then
  if [[ -n "${PINPROF_SITE_STAGE_DIR}" && -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
    verify_pinball_api_topology
  fi
  echo "Verifying deployed PinTips contracts..."
  PINTIPS_REMOTE_ARGS=(--base-url "https://pillyliu.com")
  if [[ -n "${PINPROF_SITE_STAGE_DIR}" && -n "${PINPROF_SITE_REMOTE_ROOT}" ]]; then
    PINTIPS_REMOTE_ARGS+=(--base-url "https://pinprof.com")
  fi
  node "${PINTIPS_CONTRACT_CHECK_SCRIPT}" "${PINTIPS_REMOTE_ARGS[@]}"
fi

save_website_inventory

echo "Deploy complete."
