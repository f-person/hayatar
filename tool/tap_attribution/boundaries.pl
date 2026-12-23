#!/usr/bin/env perl
# Prints where a keyboard's answer changes along each scanned line of a taps.tsv: for every row scanned
# across and every column scanned down, the runs of equal results as result@first-last.
# Usage: perl boundaries.pl <taps.tsv>
use strict; use warnings; use utf8;
binmode(STDOUT, ':encoding(UTF-8)');
open(my $table, '<:encoding(UTF-8)', $ARGV[0]) or die "cannot read $ARGV[0]: $!\n";
my (%across, %down);
<$table>;
while (<$table>) {
    chomp;
    my ($x, $y, $result) = split /\t/;
    push @{ $across{$y} }, [$x, $result];
    push @{ $down{$x} }, [$y, $result];
}
sub runs {
    my @points = sort { $a->[0] <=> $b->[0] } @_;
    my @runs;
    for my $point (@points) {
        if (@runs && $runs[-1][0] eq $point->[1]) { $runs[-1][2] = $point->[0]; }
        else { push @runs, [$point->[1], $point->[0], $point->[0]]; }
    }
    return join ' ', map { "$_->[0]\@" . ($_->[1] == $_->[2] ? $_->[1] : "$_->[1]-$_->[2]") } @runs;
}
for my $y (sort { $a <=> $b } keys %across) { print "across y=$y: ", runs(@{ $across{$y} }), "\n" if @{ $across{$y} } > 20; }
for my $x (sort { $a <=> $b } keys %down) { print "down x=$x: ", runs(@{ $down{$x} }), "\n" if @{ $down{$x} } > 20; }
