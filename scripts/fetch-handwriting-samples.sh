#!/bin/bash
# Public Wikimedia Commons scans for release list A5 (handwriting measurement). Each file keeps its Commons name in SOURCES.txt.
cd /tmp/kals-handwriting || exit 1
UA="kalsmritikosh-test/1.0 (sasmalgiri@gmail.com)"
fetch() {
  local enc
  enc=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$1")
  curl -sL -A "$UA" -o "$2" "https://commons.wikimedia.org/wiki/Special:FilePath/$enc?width=1600"
  echo "$2	$1	$(file -b "$2" | cut -c1-60)" >> SOURCES.txt
  sleep 2
}
: > SOURCES.txt
fetch "Józef_Chełmoński_list_1859.jpg" pl-letter-1859.jpg
fetch "1906-06-10_Ernst_Schlote_handschriftlicher_Brief_aus_Tsingtao_(Lifang)_an_Frl._Maria_Lüdeke_in_Linden_bei_Hannover,_Marktplatz_12,_Brief_Seite_1.jpg" de-kurrent-letter-1906.jpg
fetch "Handwritten_letter_from_Kevin_Trudeau.jpg" en-letter-trudeau.jpg
fetch "1860_census_County_Cavan,_Ireland.jpg" en-census-form-1860.jpg
fetch "Unedited_nums_and_alphabet1.jpg" en-alphabet.jpg
fetch "Lyrics_of_popular_Dusun_songs_in_Gar.jpg" ms-lyrics.jpg
fetch "Fotothek_df_hauptkatalog_0280537_&_0280538.jpg" de-catalogue-card.jpg
cat SOURCES.txt
