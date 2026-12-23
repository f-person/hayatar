#!/usr/bin/env perl
# Plans the taps that show which key a keyboard gives each point to, from a table of the keys on screen as
# keyboard_driver.pl writes it (name, label, x, y, width, height in points).
# Usage: perl plan_taps.pl <keys.tsv> <screen width> <probes.tsv to write>
# Prints one driver step per batch of probes and writes the probes in the same order: batch, x, y, sentinel.
#
# The app reports every change typed into the field and puts the field back to one space, so a batch is one
# scripted command of many taps. A batch opens with delete then space (its marker). Each probe is three taps:
# the point; a sentinel letter, the first or last key of the top row, whichever is far from the point, so that
# the probe cannot have typed it; and space, which ends the probe and returns a keyboard to its letters if
# the probe changed the page. read_taps.pl tells from what arrived between two spaces what the probe did.
#
# Points: every fourth point along the middle of each row, and every third point down three columns (the
# middle of the first and of the last key of the top row, and a gap between two keys near its centre).
use strict; use warnings; use utf8;
use List::Util qw(min max);
binmode(STDOUT, ':encoding(UTF-8)');

my ($keys_file, $screen_width, $probes_file) = @ARGV;
my ($probes_per_batch, $pause) = (10, 0.15);
open(my $table, '<:encoding(UTF-8)', $keys_file) or die "cannot read $keys_file: $!\n";
my @keys;
while (<$table>) {
    chomp;
    my %key; @key{qw(name label x y width height)} = split /\t/;
    next if $key{name} =~ /^suggestion/;
    push @keys, \%key;
}
my %rows;
push @{ $rows{ sprintf '%.0f', $_->{y} } }, $_ for @keys;
my @row_tops = sort { $a <=> $b } keys %rows;
my ($top, $bottom) = (min(map { $_->{y} } @keys), max(map { $_->{y} + $_->{height} } @keys));
my ($space) = grep { $_->{name} eq 'space' } @keys;
my ($delete) = grep { $_->{name} eq 'delete' } @keys;
die "no space or delete key on screen\n" unless $space && $delete;
sub centre { my ($key) = @_; return sprintf '%.1f %.1f', $key->{x} + $key->{width} / 2, $key->{y} + $key->{height} / 2; }

my (%seen, @points);
sub add { my ($x, $y) = @_; my $point = sprintf '%.1f %.1f', $x, $y; push @points, $point unless $seen{$point}++; }
for my $row_top (@row_tops) {
    my $y = $rows{$row_top}[0]{y} + $rows{$row_top}[0]{height} / 2;
    for (my $x = 1; $x < $screen_width; $x += 4) { add($x, $y); }
}
my @first_row = sort { $a->{x} <=> $b->{x} } @{ $rows{ $row_tops[0] } };
my $middle = $first_row[ int(@first_row / 2) ];
my $before_middle = $first_row[ int(@first_row / 2) - 1 ];
my @columns = (
    $first_row[0]{x} + $first_row[0]{width} / 2,
    ($before_middle->{x} + $before_middle->{width} + $middle->{x}) / 2,
    $first_row[-1]{x} + $first_row[-1]{width} / 2,
);
for my $x (@columns) {
    for (my $y = $top - 8; $y <= $bottom + 2; $y += 3) { add($x, $y); }
}

open(my $probes, '>:encoding(UTF-8)', $probes_file) or die "cannot write $probes_file: $!\n";
my $batch = 0;
while (my @batch_points = splice(@points, 0, $probes_per_batch)) {
    $batch++;
    my @taps = (centre($delete), centre($space));
    for my $point (@batch_points) {
        my ($x) = split / /, $point;
        my $sentinel = $x > $screen_width / 2 ? $first_row[0] : $first_row[-1];
        push @taps, $point, centre($sentinel), centre($space);
        print {$probes} join("\t", $batch, split(/ /, $point), lc $sentinel->{name}), "\n";
    }
    print 'wait:0.05 ', join(" w $pause ", map { "t $_" } @taps), "\n";
}
