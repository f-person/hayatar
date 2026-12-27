#!/usr/bin/perl
# Builds the keyboard's emoji table, HayatarKeyboard/Emoji/emoji-hy.tsv, from Unicode's emoji list and CLDR's Armenian
# names and keywords. Run again when Unicode adds emoji; the result is checked in.
# Usage: perl tool/build_emoji_table.pl [source folder, default misc/emoji]
#
# The sources are not tracked: bash tool/fetch_emoji_sources.sh downloads them.
#
# One row per emoji that the panel shows, in Unicode's order:
#   emoji, Emoji version that added it, category, its skin tones (light to dark, spaces between), name, keywords (| between)
# An emoji with a skin tone is listed with its plain form, never as a row. Of the forms with two people only those
# where both have one tone are kept.
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use FindBin;

my $project = "$FindBin::Bin/..";
my $sources = $ARGV[0] // "$project/misc/emoji";
my $output = "$project/HayatarKeyboard/Emoji/emoji-hy.tsv";

my %category_of_group = (
    'Smileys & Emotion' => 'smileysAndPeople',
    'People & Body' => 'smileysAndPeople',
    'Animals & Nature' => 'animalsAndNature',
    'Food & Drink' => 'foodAndDrink',
    'Activities' => 'activity',
    'Travel & Places' => 'travelAndPlaces',
    'Objects' => 'objects',
    'Symbols' => 'symbols',
    'Flags' => 'flags',
);

sub without_presentation_selector { my ($text) = @_; $text =~ s/\x{FE0F}//g; return $text }
sub unescaped { my ($text) = @_; $text =~ s/&lt;/</g; $text =~ s/&gt;/>/g; $text =~ s/&quot;/"/g; $text =~ s/&amp;/&/g; return $text }

my (%name, %keywords);
for my $file ('annotations-hy.xml', 'annotations-derived-hy.xml') {
    open(my $in, '<', "$sources/$file") or die "$sources/$file: $!\n";
    while (<$in>) {
        next unless /<annotation cp="([^"]+)"( type="tts")?>([^<]*)</;
        my $key = without_presentation_selector(unescaped($1));
        my $text = unescaped($3);
        if ($2) { $name{$key} = $text } else { $keywords{$key} = [map { s/^\s+|\s+$//gr } split /\|/, $text] }
    }
}

my (@rows, %row_of_plain_form, $category);
my ($without_name, $tones_without_plain_form) = (0, 0);
open(my $in, '<', "$sources/emoji-test.txt") or die "$sources/emoji-test.txt: $!\n";
while (<$in>) {
    if (/^# group: (.+?)\s*$/) { $category = $category_of_group{$1}; next }
    next unless defined $category && /^([0-9A-F ]+?)\s*; fully-qualified\s*# \S+ E(\d+\.\d+) /;
    my $version = $2;
    my @scalars = map { hex } split / /, $1;
    my $emoji = join '', map { chr } @scalars;
    my @tones = grep { $_ >= 0x1F3FB && $_ <= 0x1F3FF } @scalars;
    if (@tones) {
        next if grep { $_ != $tones[0] } @tones;
        my $plain = without_presentation_selector(join '', map { chr } grep { $_ < 0x1F3FB || $_ > 0x1F3FF } @scalars);
        my $row = $row_of_plain_form{$plain};
        if ($row) { push @{$row->{tones}}, $emoji } else { $tones_without_plain_form++ }
        next;
    }
    my $key = without_presentation_selector($emoji);
    $without_name++ unless defined $name{$key};
    my $row = { emoji => $emoji, version => $version, category => $category, tones => [],
                name => $name{$key} // '', keywords => $keywords{$key} // [] };
    push @rows, $row;
    $row_of_plain_form{$key} = $row;
}

mkdir "$project/HayatarKeyboard/Emoji";
open(my $out, '>', $output) or die "$output: $!\n";
for my $row (@rows) {
    my $name = $row->{name};
    print $out join("\t", $row->{emoji}, $row->{version}, $row->{category}, join(' ', @{$row->{tones}}), $name,
        join('|', grep { $_ ne $name } @{$row->{keywords}})), "\n";
}
close $out;
printf "%d emoji, %d of them with skin tones, %d without an Armenian name, %d toned forms without a plain form; %d bytes in %s\n",
    scalar @rows, scalar(grep { @{$_->{tones}} } @rows), $without_name, $tones_without_plain_form, -s $output, $output;
