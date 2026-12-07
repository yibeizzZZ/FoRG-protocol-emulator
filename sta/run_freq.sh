#!/usr/bin/env bash
# Multi-corner STA on the routed database from run 47702075751.
# Copies the closed SDC and replaces only the clock period.
set -euo pipefail

ROOT="${1:-.}"
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
echo "ROOT $ROOT"
find "$ROOT" -maxdepth 3 -type d | head -60
export PDK_ROOT="${PDK_ROOT:-${RUNNER_TEMP:-/tmp}/pdk}"
mkdir -p "$PDK_ROOT" "$ROOT/sta/out"

export STA_PDK_FILE="$ROOT/sta/pdk_dir.txt"
python3 - << 'PY'
import os
import ciel
from ciel.source import StaticWebDataSource
from librelane.common import get_ciel_pdk_hash

pdk = ciel.resolve_pdk_variant("ihp-sg13cmos5l")
rev = get_ciel_pdk_hash(pdk)
expect = "e73adb4045731ddec21634146d536380057f6a26"
if rev != expect:
    raise SystemExit(f"LibreLane PDK hash {rev} is not {expect}")
home = str(ciel.get_ciel_home(os.environ["PDK_ROOT"]))
version = ciel.fetch(
    home,
    pdk,
    rev,
    data_source=StaticWebDataSource("https://fossi-foundation.github.io/ciel-releases"),
    include_libraries=["sg13cmos5l_stdcell", "sg13cmos5l_sram"],
)
open(os.environ["STA_PDK_FILE"], "w").write(str(version.get_dir(home)))
PY
PDK_DIR=$(cat "$STA_PDK_FILE")
echo "PDK_DIR $PDK_DIR"
python3 -m pip install 'lln-openroad==26.4.post5'
python3 - << 'PY'
import pathlib, sys, sysconfig
print("exe", sys.executable)
root = pathlib.Path(sysconfig.get_paths()["purelib"])
print("pure", root)
for p in sorted(root.glob("*openroad*")):
    print("pkg", p.name)
PY
OPENROAD=(python3 -m openroad_bin)
echo "OPENROAD python3 -m openroad_bin"

pick_lib() {
  local pattern="$1"
  local hit
  hit=$(find "$PDK_DIR" -name "$pattern" | sort | head -1)
  if [[ -z "$hit" ]]; then
    echo "missing liberty $pattern under $PDK_DIR" >&2
    find "$PDK_DIR" -name '*.lib' | head -40 >&2
    exit 1
  fi
  echo "$hit"
}

ODB=$(find "$ROOT" -path '*/final/odb/*.odb' | head -1)
if [[ -z "${ODB}" ]]; then
  ODB=$(find "$ROOT" -name 'tt_um_protocol_oracle_u.odb' | head -1)
fi
SDC_SRC=$(find "$ROOT" -path '*/final/*' -name '*.sdc' | head -1)
if [[ -z "${SDC_SRC}" ]]; then
  SDC_SRC=$(find "$ROOT" -name '*.sdc' | head -1)
fi
if [[ -z "${ODB}" || -z "${SDC_SRC}" ]]; then
  echo "missing odb or sdc" >&2
  find "$ROOT" -type d | head -80 >&2
  exit 1
fi
echo "ODB $ODB"
echo "SDC $SDC_SRC"
find "$ROOT" -name '*.spef' | sort

spef_for() {
  local token="$1"
  local hit
  hit=$(find "$ROOT" -name '*.spef' | grep -F "$token" | head -1 || true)
  if [[ -z "$hit" ]]; then
    hit=$(find "$ROOT" -path '*/spef/nom/*' -name '*.spef' | head -1 || true)
  fi
  if [[ -z "$hit" ]]; then
    hit=$(find "$ROOT" -name '*.spef' | head -1)
  fi
  if [[ -z "$hit" ]]; then
    echo "no spef" >&2
    exit 1
  fi
  echo "$hit"
}

declare -A STDCELL SRAM TOKEN CNAME
STDCELL[typ]=$(pick_lib 'sg13cmos5l_stdcell_typ_1p20V_25C.lib')
STDCELL[slow]=$(pick_lib 'sg13cmos5l_stdcell_slow_1p08V_125C.lib')
STDCELL[fast]=$(pick_lib 'sg13cmos5l_stdcell_fast_1p32V_m40C.lib')
SRAM[typ]=$(pick_lib 'RM_IHPSG13_1P_256x16_c2_bm_bist_typ_1p20V_25C.lib')
SRAM[slow]=$(pick_lib 'RM_IHPSG13_1P_256x16_c2_bm_bist_slow_1p08V_125C.lib')
SRAM[fast]=$(pick_lib 'RM_IHPSG13_1P_256x16_c2_bm_bist_fast_1p32V_m55C.lib')
TOKEN[typ]=nom_typ
TOKEN[slow]=nom_slow
TOKEN[fast]=nom_fast
CNAME[typ]=nom_typ_1p20V_25C
CNAME[slow]=nom_slow_1p08V_125C
CNAME[fast]=nom_fast_1p32V_m40C

OUT="$ROOT/sta/freq_result.txt"
{
  echo "pdk e73adb4045731ddec21634146d536380057f6a26"
  echo "librelane 3.1.0.dev8"
  echo "odb $ODB"
  echo "sdc_source $SDC_SRC"
  "${OPENROAD[@]}" -version || true
} > "$OUT"

for mhz in 10 20 40 60; do
  case "$mhz" in
    10) period=100.0000 ;;
    20) period=50.0000 ;;
    40) period=25.0000 ;;
    60) period=16.6667 ;;
  esac
  sdc="$ROOT/sta/out/clk_${mhz}.sdc"
  python3 - "$SDC_SRC" "$period" "$sdc" << 'PY'
import re, sys
src, period, dst = sys.argv[1:]
text = open(src).read()
new, n = re.subn(
    r"(create_clock\s+-name\s+clk\s+-period\s+)[0-9.]+",
    r"\g<1>" + period,
    text,
    count=1,
)
if n != 1:
    raise SystemExit(f"clock period not replaced in {src}")
for needle in ("set_input_delay 20.0000", "set_output_delay 20.0000", "set_clock_uncertainty 0.2500"):
    if needle not in new:
        raise SystemExit(f"missing constraint {needle}")
open(dst, "w").write(new)
PY
  for corner in typ slow fast; do
    spef=$(spef_for "${TOKEN[$corner]}")
    {
      echo "RUN $mhz ${CNAME[$corner]} spef=$spef"
      echo "LIB ${STDCELL[$corner]}"
      echo "SRAM ${SRAM[$corner]}"
    } | tee -a "$OUT"
    set +e
    STA_CORNER="${CNAME[$corner]}" \
    STA_PERIOD="$period" \
    STA_ODB="$ODB" \
    STA_SPEF="$spef" \
    STA_SDC="$sdc" \
    STA_STDCELL_LIB="${STDCELL[$corner]}" \
    STA_SRAM_LIB="${SRAM[$corner]}" \
      "${OPENROAD[@]}" -exit "$SCRIPT_DIR/sta_one.tcl" > "$ROOT/sta/out/${mhz}_${corner}.log" 2>&1
    rc=$?
    set -e
    echo "OPENROAD_RC $rc" | tee -a "$OUT"
    grep '^RESULT ' "$ROOT/sta/out/${mhz}_${corner}.log" | tee -a "$OUT" || true
    if [[ $rc -ne 0 ]]; then
      tail -50 "$ROOT/sta/out/${mhz}_${corner}.log" | tee -a "$OUT"
      exit 1
    fi
  done
done

cp "$OUT" "$ROOT/sta/freq_result.txt"
echo "WROTE $OUT"
