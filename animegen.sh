#!/bin/zsh
# AnimeGen-I2V (anime fine-tune of Wan 2.2 I2V-A14B, Lightning merged, int4) on mlx-video.
#
#   ./animegen.sh FIRST.png "what happens" [options] [any mlx_video.wan_2.generate flag]
#
#   --prompt TEXT    the same as giving "what happens" after the picture
#   --end FILE       last frame: the clip runs from FIRST to FILE
#   --seconds N      length at 16 fps (default 5 = 81 frames)
#   --seed N         same seed + same inputs = same clip
#   -o FILE          output (default ~/Movies/AnimeGen/<time>.mp4)
#
# Size follows FIRST's shape at about 832x480 worth of pixels (portrait stills stay portrait).
# Settings are the model card's: euler, 4 steps, shift 3.0, guidance 1.0 (no negative prompt),
# and the prompt is prefixed with "Japanese anime style, ".
#
# The video is decoded in small tiles (--tiling aggressive): mlx-video's "auto" tiles a 5 s 480p
# clip so large that one tile needs ~95 GB, and the run dies in the decode, killed for memory or
# on Metal's GPU timeout. Aggressive tiles peak at ~13 GB and take ~50 s for the whole clip.
set -e

HERE=${0:A:h}
MODEL=${ANIMEGEN_MODEL:-"/Volumes/Samsung 1TB/LLM_Models/mlx-community/AnimeGen-I2V-A14B-Lightning-int4"}
PY="$HERE/.venv/bin/python"

if [[ $# -lt 2 ]]; then
  sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
fi
[[ -d "$MODEL" ]] || { print -u2 "Model folder not found: $MODEL (is the Samsung drive connected?)"; exit 1; }

first=$1; shift
[[ -f "$first" ]] || { print -u2 "No such picture: $first"; exit 1; }
prompt=""
if [[ $1 != -* ]]; then prompt=$1; shift; fi
end=""; seconds=5; seed=-1; out=""; extra=()
while [[ $# -gt 0 ]]; do
  case $1 in
    --prompt) prompt=$2; shift 2 ;;
    --end) end=$2; shift 2 ;;
    --seconds) seconds=$2; shift 2 ;;
    --seed) seed=$2; shift 2 ;;
    -o) out=$2; shift 2 ;;
    *) extra+=("$1"); shift ;;
  esac
done
[[ -z "$end" || -f "$end" ]] || { print -u2 "No such picture: $end"; exit 1; }
[[ -n "$prompt" ]] || { print -u2 'Say what happens: animegen.sh FIRST.png "what happens"'; exit 2; }

frames=$(( 16 * seconds + 1 ))
# Keep the still's aspect at Wan's 480p pixel budget, both sides a multiple of 16.
read width height <<< "$("$PY" -I -c '
import sys
from PIL import Image
w, h = Image.open(sys.argv[1]).size
area = 832 * 480
k = (area / (w * h)) ** 0.5
print(max(16, round(w * k / 16) * 16), max(16, round(h * k / 16) * 16))
' "$first")"

[[ $prompt == "Japanese anime style, "* ]] || prompt="Japanese anime style, $prompt"
if [[ -z "$out" ]]; then
  mkdir -p ~/Movies/AnimeGen
  out=~/Movies/AnimeGen/$(date +%Y%m%d-%H%M%S).mp4
fi

args=(--model-dir "$MODEL" --image "$first" --prompt "$prompt"
      --width $width --height $height --num-frames $frames --seed $seed
      --scheduler euler --steps 4 --shift 3.0 --guide-scale 1.0
      --tiling aggressive
      --output-path "$out")
[[ -n "$end" ]] && args+=(--end-image "$end")

print "AnimeGen -> $out"
exec "$PY" -m mlx_video.models.wan_2.generate "${args[@]}" "${extra[@]}"
