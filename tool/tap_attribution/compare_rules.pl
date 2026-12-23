#!/usr/bin/env perl
# Counts how many recorded taps two simple rules get right, from a keyboard's keys.tsv and taps.tsv:
#   cell     the key whose touch frame (as keys.tsv has it) holds the point's row and is nearest across
#   centre   the key whose centre is nearest
#   core     the key whose core is nearest: the line along the middle of its touch frame, shortened at each
#            end by half the narrowest key, so that a letter's core is its centre and a wide key's a line
# Usage: perl compare_rules.pl <keys.tsv> <taps.tsv> [right] [down]   prints the totals, then every tap a rule
#        gets wrong; right and down move every tap by so many points first (a scripted tap lands slightly off)
use strict; use warnings; use utf8;
binmode(STDOUT, ':encoding(UTF-8)');
my ($keys_file, $taps_file, $right, $down) = (@ARGV, 0, 0);
open(my $keys_table, '<:encoding(UTF-8)', $keys_file) or die;
my @keys;
while (<$keys_table>) {
    chomp;
    my %key; @key{qw(name label x y width height)} = split /\t/;
    next if $key{name} =~ /^suggestion/;
    $key{name} = lc $key{name};
    $key{name} = 'return' unless $key{name} =~ /^(.|shift|delete|more|space)$/;
    push @keys, \%key;
}
sub across_distance { my ($key, $x) = @_; return $x < $key->{x} ? $key->{x} - $x : $x > $key->{x} + $key->{width} ? $x - $key->{x} - $key->{width} : 0; }
sub by_cell {
    my ($x, $y) = @_;
    my @row = grep { $y >= $_->{y} && $y < $_->{y} + $_->{height} } @keys;
    return 'none' unless @row;
    my ($nearest) = sort { across_distance($a, $x) <=> across_distance($b, $x) } @row;
    return $nearest->{name};
}
sub by_centre {
    my ($x, $y) = @_;
    my ($nearest) = sort { $a->[0] <=> $b->[0] }
        map { [($x - $_->{x} - $_->{width} / 2) ** 2 + ($y - $_->{y} - $_->{height} / 2) ** 2, $_] } @keys;
    return $nearest->[1]{name};
}
my $narrowest = (sort { $a <=> $b } map { $_->{width} } @keys)[0];
sub by_core {
    my ($x, $y) = @_;
    my ($best, $best_distance);
    for my $key (@keys) {
        my ($from, $to) = ($key->{x} + $narrowest / 2, $key->{x} + $key->{width} - $narrowest / 2);
        my $nearest_x = $x < $from ? $from : $x > $to ? $to : $x;
        my $distance = ($x - $nearest_x) ** 2 + ($y - $key->{y} - $key->{height} / 2) ** 2;
        ($best, $best_distance) = ($key, $distance) if !defined $best_distance || $distance < $best_distance;
    }
    return $best->{name};
}
open(my $taps_table, '<:encoding(UTF-8)', $taps_file) or die;
<$taps_table>;
my ($total, %wrong, @lines) = (0);
while (<$taps_table>) {
    chomp;
    my ($x, $y, $result) = split /\t/;
    next if $result eq 'unclear' || $result eq 'none';
    $total++;
    my ($moved_x, $moved_y) = ($x + $right, $y + $down);
    my %guess = (cell => by_cell($moved_x, $moved_y), centre => by_centre($moved_x, $moved_y), core => by_core($moved_x, $moved_y));
    for my $rule (sort keys %guess) {
        next if $guess{$rule} eq $result;
        $wrong{$rule}++;
        push @lines, "$rule\t$x\t$y\trecorded $result\trule $guess{$rule}";
    }
}
printf "%d taps; wrong: cell rule %d, centre rule %d, core rule %d\n", $total, map { $wrong{$_} // 0 } qw(cell centre core);
print "$_\n" for @lines;
