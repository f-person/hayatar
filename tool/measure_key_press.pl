#!/usr/bin/env perl
# Measures what a held key changes on screen, from a screenshot at rest and screenshots during the hold.
# Usage: perl measure_key_press.pl <pixels per point> <top of the area to compare, in points> <rest.bmp> <held.bmp>...
# Picks the first held screenshot that differs from the rest one (the touch has just begun; later ones may show
# what the key did after release) and prints one tab-separated row:
# its number in the list, then x, y, width and height of the box that changed (in points), the share
# of that box that changed, and the two most frequent colours of the changed pixels.
# For a letter the box spans the key and the popup above it; for another key it is the key itself.
use strict;
use warnings;
use List::Util qw(min max sum);

my ($scale, $area_top, $rest_path, @held_paths) = @ARGV;
die "usage: measure_key_press.pl <pixels per point> <area top> <rest.bmp> <held.bmp>...\n" unless @held_paths;

sub read_bitmap {
    my ($path) = @_;
    open(my $file, '<:raw', $path) or die "cannot read $path: $!\n";
    my $data = do { local $/; <$file> };
    my ($offset) = unpack('V', substr($data, 10, 4));
    my ($width, $signed_height, undef, $bits) = unpack('l< l< v v', substr($data, 18, 12));
    return { data => $data, offset => $offset, width => $width, height => abs $signed_height, bottom_up => $signed_height > 0,
        bytes => $bits / 8, row_bytes => int(($width * $bits + 31) / 32) * 4 };
}

sub pixel {
    my ($bitmap, $x, $y) = @_;
    my $row = $bitmap->{bottom_up} ? $bitmap->{height} - 1 - $y : $y;
    my ($blue, $green, $red) = unpack('C3', substr($bitmap->{data}, $bitmap->{offset} + $row * $bitmap->{row_bytes} + $x * $bitmap->{bytes}, 3));
    return ($red, $green, $blue);
}

my $rest = read_bitmap($rest_path);
my $first_row = int($area_top * $scale);
my $best;
for my $index (0 .. $#held_paths) {
    my $held = read_bitmap($held_paths[$index]);
    my ($left, $top, $right, $bottom, $changed, %colours) = ($held->{width}, $held->{height}, -1, -1, 0);
    for (my $y = $first_row; $y < $held->{height}; $y += 2) {
        for (my $x = 0; $x < $held->{width}; $x += 2) {
            my @before = pixel($rest, $x, $y);
            my @now = pixel($held, $x, $y);
            next if abs($before[0] - $now[0]) + abs($before[1] - $now[1]) + abs($before[2] - $now[2]) < 18;
            $changed++;
            $left = min($left, $x); $right = max($right, $x); $top = min($top, $y); $bottom = max($bottom, $y);
            $colours{sprintf '#%02X%02X%02X', @now}++;
        }
    }
    next unless $changed >= 40;
    my @frequent = sort { $colours{$b} <=> $colours{$a} } keys %colours;
    $best = { number => $index + 1, changed => $changed, box => [$left, $top, $right - $left + 2, $bottom - $top + 2], colours => [@frequent[0, 1]] };
    last;
}

if ($best) {
    my ($x, $y, $width, $height) = map { sprintf '%.2f', $_ / $scale } @{ $best->{box} };
    my $share = sprintf '%.2f', $best->{changed} * 4 / ($best->{box}[2] * $best->{box}[3]);
    print join("\t", $best->{number}, $x, $y, $width, $height, $share, map { $_ // '' } @{ $best->{colours} }), "\n";
} else {
    print join("\t", 0, ('') x 7), "\n";
}
