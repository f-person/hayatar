#!/usr/bin/env perl
# Reads what the app reported while the batches of plan_taps.pl were tapped and prints one row per probe:
# x, y, what the tap did. The result is the character typed (lowercase), or space, return, delete, shift
# (the sentinel came out as a capital), more (the sentinel's place typed something else: the page had
# changed), none, or unclear when its batch did not report as many probes as it held.
# Usage: perl read_taps.pl <probes.tsv> < the app's console > taps.tsv
use strict; use warnings; use utf8;
binmode(STDIN, ':encoding(UTF-8)'); binmode(STDOUT, ':encoding(UTF-8)');

open(my $probes_table, '<:encoding(UTF-8)', $ARGV[0]) or die "cannot read $ARGV[0]: $!\n";
my %probes_of_batch;
while (<$probes_table>) {
    chomp;
    my ($batch, $x, $y, $sentinel) = split /\t/;
    push @{ $probes_of_batch{$batch} }, { x => $x, y => $y, sentinel => $sentinel };
}

# What each report says was typed onto the single space the field holds.
my @typed;
while (my $line = <STDIN>) {
    chomp $line;
    my ($mark, $kind, $text) = split /\t/, $line, 3;
    next unless defined $kind && $mark eq 'CAPTURE' && $kind eq 'typed';
    $text //= '';
    push @typed, $text eq '' ? 'delete' : $text =~ /^ [ .։]+$/ ? 'space' : $text eq ' \\n' ? 'return'
        : $text =~ /^ (.)$/ ? $1 : "text:$text";
}

# A probe's reports end with a space that is not the first of them; a batch opens with a delete right before
# such a space, which no probe leaves (after a probe that deleted comes its sentinel).
my (@batches, @group);
for my $report (@typed) {
    if ($report eq 'space' && @group) {
        if ($group[-1] eq 'delete') { push @batches, []; }
        elsif (@batches) { push @{ $batches[-1] }, [@group]; }
        @group = ();
    } else {
        push @group, $report;
    }
}

print "x\ty\tresult\n";
for my $batch (sort { $a <=> $b } keys %probes_of_batch) {
    my @probes = @{ $probes_of_batch{$batch} };
    my @groups = @{ $batches[$batch - 1] // [] };
    for my $index (0 .. $#probes) {
        my $probe = $probes[$index];
        my $result = 'unclear';
        if (@groups == @probes) {
            my @reports = @{ $groups[$index] };
            my $sentinel = $reports[-1];
            if (@reports == 1) {
                $result = lc $sentinel ne $probe->{sentinel} ? 'more' : $sentinel ne lc $sentinel ? 'shift' : 'none';
            } elsif (@reports == 2 && lc $sentinel eq $probe->{sentinel}) {
                $result = lc $reports[0];
            }
        }
        print join("\t", $probe->{x}, $probe->{y}, $result), "\n";
    }
}
