#!/usr/bin/env perl
# Measures what a keyboard looks like from a screenshot and the table of its keys: for every key the
# visible box, corner radius, face colour, shadow, and the glyph's box and colour.
# Usage: perl measure_keyboard_metrics.pl <screenshot.bmp> <keys.tsv> <pixels per point>
# The screenshot is an uncompressed BMP (sips -s format bmp). keys.tsv has one row per key: name,
# label, x, y, width, height of the area that takes its touches, in points.
# Prints one tab-separated row per key; the header row names the columns. Lengths are in points.
#
# A key's touch area is larger than the key drawn in it, and neighbouring touch areas meet, so the
# corners of a touch area show the keyboard's background and most of its pixels show the key's face.
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use List::Util qw(min max sum);

my ($bitmap_path, $keys_path, $scale) = @ARGV;
die "usage: measure_keyboard_metrics.pl <screenshot.bmp> <keys.tsv> <pixels per point>\n" unless $scale;

open(my $bitmap, '<:raw', $bitmap_path) or die "cannot read $bitmap_path: $!\n";
my $data = do { local $/; <$bitmap> };
my ($pixels_offset) = unpack('V', substr($data, 10, 4));
my ($image_width, $signed_height, undef, $bits_per_pixel) = unpack('l< l< v v', substr($data, 18, 12));
die "expected a 24 or 32 bit BMP\n" unless $bits_per_pixel == 24 || $bits_per_pixel == 32;
my $image_height = abs $signed_height;
my $bytes_per_pixel = $bits_per_pixel / 8;
my $row_bytes = int(($image_width * $bits_per_pixel + 31) / 32) * 4;

sub pixel {
    my ($x, $y) = @_;
    $x = max(0, min($image_width - 1, $x));
    $y = max(0, min($image_height - 1, $y));
    my $row = $signed_height > 0 ? $image_height - 1 - $y : $y;
    my ($blue, $green, $red) = unpack('C3', substr($data, $pixels_offset + $row * $row_bytes + $x * $bytes_per_pixel, 3));
    return [$red, $green, $blue];
}

sub distance { my ($first, $second) = @_; return sum(map { abs($first->[$_] - $second->[$_]) } 0 .. 2); }
sub hex_colour { my ($colour) = @_; return sprintf '#%02X%02X%02X', @$colour; }
sub points { my ($pixels) = @_; return sprintf '%.2f', $pixels / $scale; }

# How much of a pixel is background, 0 to 1, taking it as a blend of the background and the face.
sub background_share {
    my ($colour, $background, $face) = @_;
    my ($numerator, $denominator) = (0, 0);
    for my $channel (0 .. 2) {
        my $span = $background->[$channel] - $face->[$channel];
        $numerator += ($colour->[$channel] - $face->[$channel]) * $span;
        $denominator += $span * $span;
    }
    return 0 unless $denominator;
    return max(0, min(1, $numerator / $denominator));
}

# How far a colour is from every blend of the background and the face: large for a glyph, near zero for an edge.
sub distance_from_blends {
    my ($colour, $background, $face) = @_;
    my $share = background_share($colour, $background, $face);
    return sqrt(sum(map { ($colour->[$_] - ($face->[$_] + $share * ($background->[$_] - $face->[$_]))) ** 2 } 0 .. 2));
}

sub most_frequent_colour {
    my ($left, $top, $right, $bottom) = @_;
    my %count;
    for (my $y = $top; $y < $bottom; $y += 2) {
        for (my $x = $left; $x < $right; $x += 2) {
            $count{join ',', @{ pixel($x, $y) }}++;
        }
    }
    my ($colour) = sort { $count{$b} <=> $count{$a} } keys %count;
    return [split /,/, $colour];
}

print join("\t", qw(name label touch_x touch_y touch_width touch_height key_x key_y key_width key_height
    corner_radius background face shadow_height shadow glyph_width glyph_height glyph)), "\n";

open(my $keys, '<:encoding(UTF-8)', $keys_path) or die "cannot read $keys_path: $!\n";
while (my $row = <$keys>) {
    chomp $row;
    my ($name, $label, @touch) = split /\t/, $row;
    my ($left, $top, $right, $bottom) = map { int($_ * $scale + 0.5) } $touch[0], $touch[1], $touch[0] + $touch[2], $touch[1] + $touch[3];
    my $background = pixel($left, $top);
    my $face = most_frequent_colour($left, $top, $right, $bottom);
    my @measured = ('') x 12;
    @measured[4, 5] = (hex_colour($background), hex_colour($face));
    if (distance($background, $face) >= 6) {
        my $is_face = sub { my ($x, $y) = @_; return background_share(pixel($x, $y), $background, $face) < 0.5; };
        my ($width, $height) = ($right - $left, $bottom - $top);
        my @rows = map { $top + int($height * $_) } 0.3, 0.5, 0.7;
        my @columns = map { $left + int($width * $_) } 0.3, 0.5, 0.7;
        my $first = sub { my ($from, $to, $test) = @_; my $step = $to >= $from ? 1 : -1;
            for (my $at = $from; $at != $to + $step; $at += $step) { return $at if $test->($at); } return $from; };
        my $key_left = min(map { my $y = $_; $first->($left, $right - 1, sub { $is_face->($_[0], $y) }) } @rows);
        my $key_right = max(map { my $y = $_; $first->($right - 1, $left, sub { $is_face->($_[0], $y) }) } @rows) + 1;
        my $key_top = min(map { my $x = $_; $first->($top, $bottom - 1, sub { $is_face->($x, $_[0]) }) } @columns);
        my $key_bottom = max(map { my $x = $_; $first->($bottom - 1, $top, sub { $is_face->($x, $_[0]) }) } @columns) + 1;

        # A quarter circle of radius r leaves r * r * (1 - pi / 4) of its corner square uncovered.
        # The square stays clear of the glyph, whose pixels are darker than both colours and are skipped.
        my $corner = int(min($key_right - $key_left, $key_bottom - $key_top) * 0.3);
        my $blend_limit = 1.5 * distance($background, $face);
        my @radii;
        for my $from_right (0, 1) {
            my $uncovered = 0;
            for my $dy (0 .. $corner - 1) {
                for my $dx (0 .. $corner - 1) {
                    my $x = $from_right ? $key_right - 1 - $dx : $key_left + $dx;
                    my $colour = pixel($x, $key_top + $dy);
                    $uncovered += background_share($colour, $background, $face) if distance($colour, $face) <= $blend_limit;
                }
            }
            push @radii, sqrt($uncovered / (1 - 3.14159265 / 4));
        }

        my ($shadow_height, $shadow) = (0, $background);
        my $middle = int(($key_left + $key_right) / 2);
        for my $y ($key_bottom .. min($image_height - 1, $key_bottom + 6 * $scale)) {
            my $colour = pixel($middle, $y);
            last if distance($colour, $background) < 3;
            $shadow_height++;
            $shadow = $colour if sum(@$colour) < sum(@$shadow);
        }

        my ($glyph_left, $glyph_top, $glyph_right, $glyph_bottom, $glyph) = ($key_right, $key_bottom, $key_left, $key_top, $face);
        # Columns stay clear of the corners, so rows need only clear the edge's blend: a glyph may fill a short key's height.
        my $inset = int(max(@radii)) + 1;
        for my $y ($key_top + 3 .. $key_bottom - 1 - 3) {
            for my $x ($key_left + $inset .. $key_right - 1 - $inset) {
                my $colour = pixel($x, $y);
                next if distance_from_blends($colour, $background, $face) < 45;
                $glyph_left = min($glyph_left, $x); $glyph_right = max($glyph_right, $x);
                $glyph_top = min($glyph_top, $y); $glyph_bottom = max($glyph_bottom, $y);
                $glyph = $colour if distance($colour, $face) > distance($glyph, $face);
            }
        }
        my $has_glyph = $glyph_right >= $glyph_left;

        @measured = (
            points($key_left), points($key_top), points($key_right - $key_left), points($key_bottom - $key_top),
            points(sum(@radii) / @radii), hex_colour($background), hex_colour($face),
            points($shadow_height), $shadow_height ? hex_colour($shadow) : '',
            $has_glyph ? (points($glyph_right - $glyph_left + 1), points($glyph_bottom - $glyph_top + 1), hex_colour($glyph)) : ('', '', ''),
        );
    }
    print join("\t", $name, $label, @touch, @measured), "\n";
}
