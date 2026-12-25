#!/usr/bin/env bash
# Builds hayatar_hyw, the classical-spelling dictionary with word counts, from the Western Armenian Wikipedia's dump
# in misc/hyw-mix/: counts its words in classical spelling on the builder, compiles hayatar_hyw
# (tool/compile_dictionaries.sh), reports how much of the text it knows and measures slides over it beside
# hayatar_hy's. Each step's output is kept in misc/hyw-mix/*.log; the count is redone only when the dump or the
# counting script is newer than its result. Usage: bash tool/corpus/build_hyw_mix.sh
set -euo pipefail
project_dir=$(cd "$(dirname "$0")/../.." && pwd)
cd "$project_dir"
folder=misc/hyw-mix
dump_name=hywwiki-latest-pages-articles.xml.bz2
dump="$folder/$dump_name"
words="$folder/hywwiki-words.tsv"

if [ ! -f "$dump" ]; then
  cat >&2 <<EOF
Missing $project_dir/$dump.
The VM's proxy refuses dumps.wikimedia.org; download it on the Mac, or allow that host and run this from the VM:
  mkdir -p $project_dir/$folder && cd $project_dir/$folder && curl -L -C - -O https://dumps.wikimedia.org/hywwiki/latest/$dump_name
EOF
  exit 1
fi

if [ ! -s "$words" ] || [ "$words" -ot "$dump" ] || [ "$words" -ot tool/corpus/count_words.py ]; then
  echo "counting the words of $dump on the builder: $folder/count.log"
  ssh builder "cd $(printf %q "$project_dir") && python3 -m doctest tool/corpus/count_words.py \
    && python3 -u tool/corpus/count_words.py $dump $words.partial classical" > "$folder/count.log" 2>&1
  mv "$words.partial" "$words"
  tail -1 "$folder/count.log"
fi

bash tool/compile_dictionaries.sh hayatar_hyw 2>&1 | tee "$folder/compile.log"
bash tool/corpus/report_coverage.sh "$words" 30 wooorm_hyw hayatar_hyw hayatar_hy 2>&1 | tee "$folder/coverage.log"
{
  for noise in 0.25 0.5; do
    echo "== hayatar_hyw over hywwiki, noise $noise"
    bash tool/corpus/swipe_quality.sh 10000 "$noise" hayatar_hyw "$words"
    echo "== hayatar_hy over hywiki, noise $noise"
    bash tool/corpus/swipe_quality.sh 10000 "$noise" hayatar_hy
  done
} 2>&1 | tee "$folder/swipe-quality.log"
