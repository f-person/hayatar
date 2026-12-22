#!/usr/bin/env perl
# Measures the band above a keyboard's keys, where iOS shows suggestions: what is drawn in it.
# Usage: perl measure_suggestion_bar.pl <screenshot.bmp> <band top> <band bottom> <pixels per point>
# The band runs from the top of the keyboard to the top of its first row of keys, in points.
# Prints one tab-separated row for the band and one per thing drawn in it, left to right: a `text`
# (a suggestion or a symbol) or a `divider` (a thin vertical line). Lengths are in points.
use strict;
use warnings;
use List::Util qw(min max sum);

my ($bitmap_path, $band_top, $band_bottom, $scale) = @ARGV;
die "usage: measure_suggestion_bar.pl <screenshot.bmp> <band top> <band bottom> <pixels per point>\n" unless $scale;

open(my $bitmap, '<:raw', $bitmap_path) or die "cannot read $bitmap_path: $!\n";
my $data = do { local $/; <$bitmap> };
my ($pixels_offset) = unpack('V', substr($data, 10, 4));
my ($image_width, $signed_height, undef, $bits_per_pixel) = unpack('l< l< v v', substr($data, 18, 12));
my $image_height = abs $signed_height;
my $bytes_per_pixel = $bits_per_pixel / 8;
my $row_bytes = int(($image_width * $bits_per_pixel + 31) / 32) * 4;

sub pixel {
    my ($x, $y) = @_;
    my $row = $signed_height > 0 ? $image_height - 1 - $y : $y;
    my ($blue, $green, $red) = unpack('C3', substr($data, $pixels_offset + $row * $row_bytes + $x * $bytes_per_pixel, 3));
    return [$red, $green, $blue];
}
sub distance { my ($first, $second) = @_; return sum(map { abs($first->[$_] - $second->[$_]) } 0 .. 2); }
sub hex_colour { my ($colour) = @_; return sprintf '#%02X%02X%02X', @$colour; }
sub points { my ($pixels) = @_; return sprintf '%.2f', $pixels / $scale; }

# The rounded top corners of the keyboard and the edges of the screen are left out.
my $side_inset = int(12 * $scale);
my ($top, $bottom) = (int($band_top * $scale) + int(4 * $scale), int($band_bottom * $scale) - 1);
my ($left, $right) = ($side_inset, $image_width - 1 - $side_inset);

my %count;
for (my $y = $top; $y <= $bottom; $y += 3) {
    for (my $x = $left; $x <= $right; $x += 3) { $count{join ',', @{ pixel($x, $y) }}++; }
}
my ($most_frequent) = sort { $count{$b} <=> $count{$a} } keys %count;
my $background = [split /,/, $most_frequent];

print join("\t", qw(kind x y width height colour)), "\n";
print join("\t", 'band', 0, $band_top, points($image_width), sprintf('%.2f', $band_bottom - $band_top), hex_colour($background)), "\n";

# Columns that hold something drawn, joined into one thing when less than 4 points apart.
my (@things, $current);
for my $x ($left .. $right) {
    my ($first, $last, $strongest);
    for my $y ($top .. $bottom) {
        my $colour = pixel($x, $y);
        next if distance($colour, $background) < 24;
        $first //= $y;
        $last = $y;
        $strongest = $colour if !$strongest || distance($colour, $background) > distance($strongest, $background);
    }
    next unless defined $first;
    if (!$current || $x - $current->{right} > 4 * $scale) {
        $current = { left => $x, right => $x, top => $first, bottom => $last, colour => $strongest };
        push @things, $current;
    } else {
        $current->{right} = $x;
        $current->{top} = min($current->{top}, $first);
        $current->{bottom} = max($current->{bottom}, $last);
        $current->{colour} = $strongest if distance($strongest, $background) > distance($current->{colour}, $background);
    }
}
for my $thing (@things) {
    my $width = $thing->{right} - $thing->{left} + 1;
    # The highlight on the keyboard's rounded top corners is a few pixels of noise.
    next if $width < 3 * $scale && $thing->{bottom} - $thing->{top} + 1 < 3 * $scale;
    print join("\t", ($width <= 1.5 * $scale ? 'divider' : 'text'), points($thing->{left}), points($thing->{top}),
        points($width), points($thing->{bottom} - $thing->{top} + 1), hex_colour($thing->{colour})), "\n";
}
