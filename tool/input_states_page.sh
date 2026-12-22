#!/usr/bin/env bash
# Builds index.html in a capture folder of tool/capture_input_states.sh: one card per input state with
# the keyboards side by side, images embedded. A custom keyboard whose capture is the same picture as a system
# keyboard's was replaced by iOS in that state, and the card says so. Needs macOS (sips).
# Usage: bash tool/input_states_page.sh <capture folder>
set -euo pipefail

results_directory="$1"
keyboards=()
while IFS=$'\t' read -r keyboard _; do keyboards+=("$keyboard"); done < "$results_directory/keyboards.tsv"
pixels_per_point=1.5
margin_points=10
same_picture_tolerance=0.05

read -r screen_width screen_height _ < "$results_directory/screen.tsv"
keyboard_tables=()
for keyboard in "${keyboards[@]}"; do keyboard_tables+=("$results_directory/$keyboard.tsv"); done
crop_top="$(awk -F'\t' -v top="$screen_height" -v margin="$margin_points" \
  '$2 != "" && $2 - margin < top { top = $2 - margin } END { print (top < 0 ? 0 : top) }' "${keyboard_tables[@]}")"
image_width="$(awk -v w="$screen_width" -v s="$pixels_per_point" 'BEGIN { printf "%d", w * s }')"
crop_offset="$(awk -v t="$crop_top" -v s="$pixels_per_point" 'BEGIN { printf "%d", t * s }')"
crop_height="$(awk -v h="$screen_height" -v t="$crop_top" -v s="$pixels_per_point" 'BEGIN { printf "%d", (h - t) * s }')"

work_directory="$(mktemp -d)"
trap 'rm -rf "$work_directory"' EXIT

keyboard_name() { awk -F'\t' -v key="$1" '$1 == key { print $2 }' "$results_directory/keyboards.tsv"; }
keyboard_kind() { awk -F'\t' -v key="$1" '$1 == key { print $3 }' "$results_directory/keyboards.tsv"; }

escape_html() { sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }

# Prints the path of a state's screenshot scaled and cropped to the keyboard area, making it on first use.
cropped_image() {
  local keyboard="$1" state_id="$2"
  local cropped="$work_directory/$keyboard/$state_id.jpg" scaled="$work_directory/scaled.jpg"
  if [ ! -f "$cropped" ]; then
    mkdir -p "$work_directory/$keyboard"
    sips --resampleWidth "$image_width" -s format jpeg -s formatOptions 70 "$results_directory/$keyboard/$state_id.png" --out "$scaled" >/dev/null
    sips -c "$crop_height" "$image_width" --cropOffset "$crop_offset" 0 "$scaled" --out "$cropped" >/dev/null
  fi
  echo "$cropped"
}

# Prints the share of bytes that differ between two same-sized pictures.
picture_difference() {
  local first="$work_directory/first.bmp" second="$work_directory/second.bmp"
  sips -s format bmp "$1" --out "$first" >/dev/null
  sips -s format bmp "$2" --out "$second" >/dev/null
  awk -v differing="$(cmp -l "$first" "$second" | wc -l)" -v total="$(wc -c < "$first")" 'BEGIN { printf "%.4f", differing / total }'
}

# Succeeds when a custom keyboard's capture is the same picture as some system keyboard's capture of that state.
was_replaced_by_ios() {
  local custom_keyboard="$1" state_id="$2" keyboard difference
  for keyboard in "${keyboards[@]}"; do
    [ "$(keyboard_kind "$keyboard")" = system ] || continue
    difference="$(picture_difference "$(cropped_image "$custom_keyboard" "$state_id")" "$(cropped_image "$keyboard" "$state_id")")"
    if awk -v d="$difference" -v t="$same_picture_tolerance" 'BEGIN { exit !(d < t) }'; then return 0; fi
  done
  return 1
}

keyboard_height() {
  awk -F'\t' -v id="$2" '$1 == id { print $3 }' "$results_directory/$1.tsv"
}

page="$results_directory/index.html"
state_count="$(wc -l < "$results_directory/states.tsv" | tr -d ' ')"
{
  cat <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Input states: $(basename "$results_directory")</title>
<style>
  :root { --image-height: 300px; color-scheme: light dark;
    --page: #f4f4f1; --card: #ffffff; --ink: #1d1d1b; --muted: #6b6b66; --line: #deded8; --accent: #8a3b12; --differs: #b3261e; }
  @media (prefers-color-scheme: dark) {
    :root { --page: #161615; --card: #222220; --ink: #ecece7; --muted: #a3a39c; --line: #3a3a36; --accent: #f0a070; --differs: #ff8a80; }
  }
  * { box-sizing: border-box; }
  body { margin: 0; background: var(--page); color: var(--ink); font: 14px/1.45 -apple-system, "Segoe UI", system-ui, sans-serif; }
  header { padding: 28px 24px 8px; max-width: 1100px; }
  h1 { margin: 0 0 6px; font-size: 26px; letter-spacing: -0.01em; }
  header p { margin: 0 0 6px; color: var(--muted); max-width: 75ch; }
  .controls { position: sticky; top: 0; z-index: 2; display: flex; flex-wrap: wrap; gap: 10px 22px; align-items: center;
    padding: 10px 24px; background: var(--page); border-bottom: 1px solid var(--line); }
  .controls label { display: flex; align-items: center; gap: 8px; color: var(--muted); }
  .controls input[type=range] { width: 220px; accent-color: var(--accent); }
  .controls input[type=search], .controls select { font: inherit; color: var(--ink); background: var(--card);
    border: 1px solid var(--line); border-radius: 6px; padding: 4px 8px; }
  output { color: var(--ink); font-variant-numeric: tabular-nums; min-width: 5ch; }
  section { padding: 8px 24px 20px; }
  h2 { margin: 22px 0 2px; font-size: 18px; }
  .summary { margin: 0 0 12px; color: var(--muted); }
  .grid { display: flex; flex-wrap: wrap; gap: 14px; align-items: flex-start; }
  article { width: min-content; background: var(--card); border: 1px solid var(--line); border-radius: 10px; padding: 12px; }
  h3 { margin: 0; font-size: 15px; }
  .occurrence { margin: 4px 0 6px; color: var(--muted); }
  .traits { margin: 0 0 10px; font: 11.5px/1.45 ui-monospace, SFMono-Regular, Menlo, monospace; color: var(--muted); overflow-wrap: anywhere; }
  .keyboards { display: flex; gap: 10px; }
  figure { margin: 0; }
  figure img { display: block; height: var(--image-height); width: auto; border-radius: 6px; border: 1px solid var(--line); }
  figcaption { margin-top: 5px; font-size: 12px; white-space: nowrap; }
  figcaption span { color: var(--muted); font-variant-numeric: tabular-nums; }
  article.differs figcaption span { color: var(--differs); }
  p.replaced { margin: 0 0 10px; padding: 6px 8px; border-left: 3px solid var(--accent); background: var(--page); font-size: 12.5px; }
  [hidden] { display: none !important; }
</style>
</head>
<body>
<header>
  <h1>Input states: $(keyboard_name "${keyboards[0]}")$(for keyboard in "${keyboards[@]:1}"; do printf ' vs %s' "$(keyboard_name "$keyboard")"; done)</h1>
  <p>$state_count input states captured on $(basename "$results_directory") (${screen_width} × ${screen_height} pt), $(date +%Y-%m-%d). Each image is the screen from ${crop_top} pt down, so every keyboard sits on the same baseline. The number under an image is the keyboard height iOS reported; it is red where the keyboards differ. A card with a marked note is a state where iOS shows its own keyboard in place of the custom one.</p>
</header>
<div class="controls">
  <label>Image height <input id="height" type="range" min="120" max="900" step="10" value="300"><output id="heightValue"></output></label>
  <label>Section <select id="section"><option value="">All</option></select></label>
  <label>Filter <input id="filter" type="search" placeholder="title, trait, id"></label>
  <label><input id="differing" type="checkbox"> Only where heights differ</label>
  <label>Custom keyboard <select id="replacement"><option value="">All states</option><option value="shown">Only where it is shown</option><option value="replaced">Only where iOS replaces it</option></select></label>
</div>
HTML

  current_section=""
  while IFS=$'\t' read -r state_id section_id section title occurrence host traits document; do
    [ -f "$results_directory/${keyboards[0]}/$state_id.png" ] || continue
    if [ "$section_id" != "$current_section" ]; then
      [ -z "$current_section" ] || printf '</div>\n</section>\n'
      current_section="$section_id"
      printf '<section data-section="%s" data-title="%s">\n<h2>%s</h2>\n<div class="grid">\n' \
        "$section_id" "$(escape_html <<<"$section")" "$(escape_html <<<"$section")"
    fi
    heights=""
    figures=""
    replacement_notes=""
    for keyboard in "${keyboards[@]}"; do
      height="$(keyboard_height "$keyboard" "$state_id")"
      heights="$heights ${height:-none}"
      figures="$figures<figure><img alt=\"$(keyboard_name "$keyboard")\" src=\"data:image/jpeg;base64,$(base64 -i "$(cropped_image "$keyboard" "$state_id")" | tr -d '\n')\"><figcaption>$(keyboard_name "$keyboard") <span>${height:+$height pt}${height:-no keyboard}</span></figcaption></figure>"
      if [ "$(keyboard_kind "$keyboard")" = custom ] && was_replaced_by_ios "$keyboard" "$state_id"; then
        replacement_notes="$replacement_notes<p class=\"replaced\">iOS shows its own keyboard here in place of $(keyboard_name "$keyboard").</p>"
      fi
    done
    card_classes=""
    [ "$(tr ' ' '\n' <<<"$heights" | sed '/^$/d' | sort -u | wc -l | tr -d ' ')" = 1 ] || card_classes="differs"
    [ -z "$replacement_notes" ] || card_classes="$card_classes replaced"
    printf '<article class="%s">\n<h3>%s</h3>\n<p class="occurrence">%s</p>\n<p class="traits">%s<br>%s, text %s<br>%s</p>\n%s\n<div class="keyboards">%s</div>\n</article>\n' \
      "$card_classes" "$(escape_html <<<"$title")" "$(escape_html <<<"$occurrence")" "$(escape_html <<<"$state_id")" \
      "$(escape_html <<<"$host")" "$(escape_html <<<"$document")" "$(escape_html <<<"$traits")" "$replacement_notes" "$figures"
  done < "$results_directory/states.tsv"
  printf '</div>\n</section>\n'

  cat <<'HTML'
<script>
  const root = document.documentElement;
  const height = document.getElementById('height');
  const heightValue = document.getElementById('heightValue');
  const section = document.getElementById('section');
  const filter = document.getElementById('filter');
  const differing = document.getElementById('differing');
  const replacement = document.getElementById('replacement');
  const sections = [...document.querySelectorAll('section')];

  for (const element of sections) section.add(new Option(element.dataset.title, element.dataset.section));

  function applyHeight() {
    root.style.setProperty('--image-height', height.value + 'px');
    heightValue.textContent = height.value + ' px';
    try { localStorage.setItem('inputStatesImageHeight', height.value); } catch (error) {}
  }

  function applyFilters() {
    const words = filter.value.toLowerCase().split(/\s+/).filter(Boolean);
    for (const element of sections) {
      let visibleCards = 0;
      for (const card of element.querySelectorAll('article')) {
        const text = card.textContent.toLowerCase();
        const isReplaced = card.classList.contains('replaced');
        const isVisible = words.every(word => text.includes(word))
          && (!differing.checked || card.classList.contains('differs'))
          && (replacement.value === '' || (replacement.value === 'replaced') === isReplaced);
        card.hidden = !isVisible;
        if (isVisible) visibleCards += 1;
      }
      element.hidden = visibleCards === 0 || (section.value !== '' && section.value !== element.dataset.section);
    }
  }

  try { height.value = localStorage.getItem('inputStatesImageHeight') || height.value; } catch (error) {}
  height.addEventListener('input', applyHeight);
  section.addEventListener('change', applyFilters);
  filter.addEventListener('input', applyFilters);
  differing.addEventListener('change', applyFilters);
  replacement.addEventListener('change', applyFilters);
  applyHeight();
</script>
</body>
</html>
HTML
} > "$work_directory/index.html"
cp "$work_directory/index.html" "$page"
echo "$page"
