#!/usr/bin/env perl
# Builds the page that compares the measured iOS keyboards: a summary of the letters page side by
# side, then every distinct layout each keyboard showed, drawn from the numbers.
# Usage: perl tool/keyboard_metrics_page.pl <reference run folder> <appearance> <keyboards.tsv> > index.html
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use List::Util qw(min max sum first);

my ($reference_directory, $appearance, $keyboards_table) = @ARGV;
die "usage: keyboard_metrics_page.pl <reference run folder> <appearance> <keyboards.tsv>\n" unless $keyboards_table;
my $summary_state = 'keyboardType.default';

my @keyboards;
open(my $table, '<:encoding(UTF-8)', $keyboards_table) or die "cannot read $keyboards_table: $!\n";
while (my $row = <$table>) {
    chomp $row;
    my ($id, $name, $kind) = split /\t/, $row;
    push @keyboards, { id => $id, name => $name } if $kind eq 'system' && -d "$reference_directory/$id/metrics-$appearance";
}

sub read_keys {
    my ($path) = @_;
    open(my $file, '<:encoding(UTF-8)', $path) or die "cannot read $path: $!\n";
    my $header = <$file>;
    chomp $header;
    my @columns = split /\t/, $header;
    my @keys;
    while (my $row = <$file>) {
        chomp $row;
        my %key;
        @key{@columns} = split /\t/, $row, -1;
        push @keys, \%key;
    }
    return \@keys;
}

sub escape { my ($text) = @_; $text =~ s/&/&amp;/g; $text =~ s/</&lt;/g; $text =~ s/>/&gt;/g; return $text; }
sub is_letter { my ($key) = @_; return length($key->{label}) == 1 && lc $key->{label} ne uc $key->{label}; }
sub is_measured { my ($key) = @_; return $key->{key_width} ne ''; }
sub number { my ($value) = @_; my $text = sprintf '%.2f', $value; $text =~ s/\.?0+$//; return $text; }

sub most_common {
    my %count;
    $count{$_}++ for @_;
    my ($value) = sort { $count{$b} <=> $count{$a} || $a cmp $b } keys %count;
    return $value // '';
}

sub rows_of {
    my ($keys) = @_;
    my %row;
    push @{ $row{ $_->{touch_y} } }, $_ for @$keys;
    return map { $row{$_} } sort { $a <=> $b } keys %row;
}

# The facts of one layout that the two keyboards are compared on.
sub summary_of {
    my ($keys) = @_;
    my @letters = grep { is_letter($_) && is_measured($_) } @$keys;
    my @measured = grep { is_measured($_) } @$keys;
    return () unless @letters;
    my @rows = rows_of($keys);
    my $row_pitch = @rows > 1 ? $rows[1][0]{touch_y} - $rows[0][0]{touch_y} : 0;
    my $named = sub { my ($name) = @_; my $key = first { lc $_->{name} eq $name } @$keys; return $key && is_measured($key) ? number($key->{key_width}) . ' pt' : 'none'; };
    my $return_key = $rows[-1][-1];
    return (
        'Rows of keys' => scalar(@rows),
        'Keys per row' => join(' · ', map { scalar @$_ } @rows),
        'Letter key, drawn' => number(most_common(map { $_->{key_width} } @letters)) . ' × ' . number(most_common(map { $_->{key_height} } @letters)) . ' pt',
        'Letter key, touch area' => number(most_common(map { $_->{touch_width} } @letters)) . ' × ' . number(most_common(map { $_->{touch_height} } @letters)) . ' pt',
        'Gap between keys in a row' => sprintf('%.1f', most_common(map { $_->{touch_width} - $_->{key_width} } @letters)) . ' pt',
        'Gap between rows' => sprintf('%.1f', $row_pitch - most_common(map { $_->{key_height} } @letters)) . ' pt',
        'Row pitch' => number($row_pitch) . ' pt',
        'Left margin of the first row' => number($rows[0][0]{key_x}) . ' pt',
        'Corner radius' => number(most_common(map { $_->{corner_radius} } @measured)) . ' pt',
        'Shadow under a key' => number(most_common(map { $_->{shadow_height} } @measured)) . ' pt',
        'Keyboard background' => most_common(map { $_->{background} } @measured),
        'Letter key face' => most_common(map { $_->{face} } @letters),
        'Letter colour' => most_common(map { $_->{glyph} } @letters),
        'Letter height (tallest capital or lowercase)' => number(max(map { $_->{glyph_height} || 0 } @letters)) . ' pt',
        'Shift key width' => $named->('shift'),
        'Delete key width' => $named->('delete'),
        'Numbers key width' => $named->('more'),
        'Space bar width' => $named->('space'),
        'Return key width' => is_measured($return_key) ? number($return_key->{key_width}) . ' pt' : 'none',
        'Return key face' => $return_key->{face},
    );
}

sub swatch {
    my ($value) = @_;
    return escape($value) unless $value =~ /^#[0-9A-F]{6}$/;
    return qq{<span class="swatch" style="background:$value"></span>$value};
}

# Two states share a layout when every key has the same boxes, face and, for named keys, the same name.
sub signature_of {
    my ($keys) = @_;
    return join '|', map {
        my $key = $_;
        join ',', (length($key->{name}) > 1 ? $key->{name} : (is_letter($key) ? 'letter' : $key->{label})),
            @{$key}{qw(touch_x touch_y touch_width touch_height key_width key_height face)};
    } @$keys;
}

sub drawing_of {
    my ($keys) = @_;
    my @measured = grep { is_measured($_) } @$keys;
    return '<p class="note">Nothing measurable: the keys do not stand out from the background.</p>' unless @measured;
    my $top = min(map { $_->{touch_y} } @$keys) - 6;
    my $bottom = max(map { $_->{touch_y} + $_->{touch_height} } @$keys) + 6;
    my $width = max(map { $_->{touch_x} + $_->{touch_width} } @$keys) + min(map { $_->{touch_x} } @$keys);
    my $background = most_common(map { $_->{background} } @measured);
    my $svg = sprintf '<svg viewBox="0 %s %s %s" role="img"><rect x="0" y="%s" width="%s" height="%s" fill="%s"/>',
        $top, $width, $bottom - $top, $top, $width, $bottom - $top, $background;
    for my $key (@measured) {
        my $label = length($key->{label}) <= 2 && $key->{label} ne '' ? $key->{label} : $key->{name};
        my $title = "$key->{name}: drawn $key->{key_width} × $key->{key_height} pt at $key->{key_x}, $key->{key_y}; touch area $key->{touch_width} × $key->{touch_height} pt; radius $key->{corner_radius} pt; face $key->{face}";
        $svg .= sprintf '<g><title>%s</title><rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="%s"/><text x="%s" y="%s" fill="%s" font-size="%s">%s</text></g>',
            escape($title), @{$key}{qw(key_x key_y key_width key_height corner_radius face)},
            $key->{key_x} + $key->{key_width} / 2, $key->{key_y} + $key->{key_height} / 2,
            $key->{glyph} || '#888888', length($label) > 2 ? 9 : 15, escape($label);
    }
    return "$svg</svg>";
}

my (%summary, %layouts, %state_count);
for my $keyboard (@keyboards) {
    my $directory = "$reference_directory/$keyboard->{id}/metrics-$appearance";
    my %by_signature;
    for my $path (sort glob "$directory/*.tsv") {
        my ($state) = $path =~ m{([^/]+)\.tsv$};
        my $keys = read_keys($path);
        next unless @$keys;
        $state_count{ $keyboard->{id} }++;
        $summary{ $keyboard->{id} } = { summary_of($keys) } if $state eq $summary_state;
        my $layout = $by_signature{ signature_of($keys) } //= { keys => $keys, states => [] };
        push @{ $layout->{states} }, $state;
    }
    $layouts{ $keyboard->{id} } = [sort { @{ $b->{states} } <=> @{ $a->{states} } } values %by_signature];
}

my @facts = do { my @pairs = summary_of(read_keys("$reference_directory/$keyboards[0]{id}/metrics-$appearance/$summary_state.tsv")); map { $pairs[2 * $_] } 0 .. $#pairs / 2; };
my ($run_name) = $reference_directory =~ m{([^/]+)/?$};

print <<"HTML";
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Keyboard metrics: $run_name, $appearance</title>
<style>
  :root { color-scheme: light dark; --page: #f4f4f1; --card: #ffffff; --ink: #1d1d1b; --muted: #66665f; --line: #deded8; --accent: #8a3b12; --differs: #fbe9dd; }
  \@media (prefers-color-scheme: dark) { :root { --page: #161615; --card: #222220; --ink: #ecece7; --muted: #a3a39c; --line: #3a3a36; --accent: #f0a070; --differs: #40281a; } }
  * { box-sizing: border-box; }
  body { margin: 0; background: var(--page); color: var(--ink); font: 15px/1.5 -apple-system, "Segoe UI", system-ui, sans-serif; }
  main { max-width: 1180px; margin: 0 auto; padding: 32px 24px 80px; }
  h1 { font-size: 27px; margin: 0 0 6px; letter-spacing: -0.01em; }
  h2 { font-size: 20px; margin: 40px 0 8px; padding-top: 14px; border-top: 1px solid var(--line); }
  h3 { font-size: 15px; margin: 0 0 6px; }
  p { margin: 0 0 10px; max-width: 80ch; }
  .note { color: var(--muted); font-size: 13.5px; }
  table { border-collapse: collapse; background: var(--card); border: 1px solid var(--line); border-radius: 10px; overflow: hidden; font-size: 14.5px; }
  th, td { text-align: left; padding: 7px 14px; border-bottom: 1px solid var(--line); font-variant-numeric: tabular-nums; }
  th { color: var(--muted); font-size: 13px; font-weight: 600; }
  tr:last-child td { border-bottom: 0; }
  tr.differs td { background: var(--differs); }
  tr.differs td:first-child { box-shadow: inset 3px 0 0 var(--accent); }
  .swatch { display: inline-block; width: 14px; height: 14px; border-radius: 3px; border: 1px solid var(--line); vertical-align: -2px; margin-right: 6px; }
  .layouts { display: grid; grid-template-columns: repeat(auto-fill, minmax(360px, 1fr)); gap: 14px; }
  .layout { background: var(--card); border: 1px solid var(--line); border-radius: 10px; padding: 12px; }
  .layout svg { display: block; width: 100%; height: auto; border-radius: 6px; }
  .layout svg text { text-anchor: middle; dominant-baseline: central; font-family: -apple-system, system-ui, sans-serif; }
  .states { margin: 8px 0 0; color: var(--muted); font: 12px/1.5 ui-monospace, SFMono-Regular, Menlo, monospace; overflow-wrap: anywhere; }
</style>
</head>
<body>
<main>
<h1>Keyboard metrics: ${\ join(' and ', map { escape($_->{name}) } @keyboards)}</h1>
<p>Measured from the $appearance captures of $run_name. Touch areas come from the screen's accessibility tree; everything drawn (the key's box, corner radius, colours, shadow, glyph) is measured from the pixels of the screenshot. Lengths are in points; a pixel is a third of a point, so drawn lengths are exact to about 0.33 pt.</p>

<h2>The letters page, side by side</h2>
<p class="note">State <code>$summary_state</code>. A marked row is one where the keyboards differ.</p>
<table>
<tr><th>Measure</th>${\ join('', map { '<th>' . escape($_->{name}) . '</th>' } @keyboards)}</tr>
HTML

for my $fact (@facts) {
    my @values = map { $summary{ $_->{id} }{$fact} // '' } @keyboards;
    my %distinct = map { $_ => 1 } @values;
    printf qq{<tr%s><td>%s</td>%s</tr>\n}, (keys %distinct > 1 ? ' class="differs"' : ''), escape($fact), join('', map { '<td>' . swatch($_) . '</td>' } @values);
}
print "</table>\n";

for my $keyboard (@keyboards) {
    my @layouts = @{ $layouts{ $keyboard->{id} } };
    printf qq{<h2>%s: %d distinct layouts across %d states</h2>\n}, escape($keyboard->{name}), scalar(@layouts), $state_count{ $keyboard->{id} };
    print qq{<p class="note">States are grouped when every key has the same touch area, drawn size and face colour. Letter case does not split a group. Hover a key for its numbers.</p>\n<div class="layouts">\n};
    for my $layout (@layouts) {
        my $count = scalar @{ $layout->{states} };
        printf qq{<div class="layout"><h3>%d state%s</h3>%s<p class="states">%s</p></div>\n},
            $count, ($count == 1 ? '' : 's'), drawing_of($layout->{keys}), escape(join(' · ', @{ $layout->{states} }));
    }
    print "</div>\n";
}

print "</main>\n</body>\n</html>\n";
