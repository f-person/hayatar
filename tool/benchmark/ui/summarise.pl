#!/usr/bin/perl
# Summarises one run of the real-keyboard benchmark: perl summarise.pl <results folder>
use strict; use warnings;
use Time::Local;
my $folder = shift or die "usage: summarise.pl <results folder>\n";

sub percentile { my ($sorted, $fraction) = @_; return 'n/a' unless @$sorted; my $i = int($fraction * $#$sorted + 0.5); sprintf '%.0f', $sorted->[$i]; }

my (@keys, %done, $keyboard_root);
open(my $bench, '<', "$folder/bench.csv") or die "no bench.csv in $folder\n";
while (<$bench>) {
    chomp; my @f = split /,/;
    if ($f[1] eq 'key') { push @keys, { index => $f[2], kind => $f[3], start => $f[4], end => $f[5] }; }
    if ($f[1] eq 'done') { %done = map { split /=/, $_, 2 } @f[2 .. $#f]; }
    if ($f[1] eq 'keyboard') { $keyboard_root = $f[2]; }
}
my (@lookups, $faults, $errors, $loads, $controllers, $deinits) = ((), 0, 0, 0, 0, 0);
if (open(my $log, '<', "$folder/extension.log")) {
    while (<$log>) {
        next unless /^(\d{4})-(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)\.(\d+)\s+(\S+)/;
        my $epoch = timelocal($6, $5, $4, $3, $2 - 1, $1) + "0.$7";
        my $type = $8;
        $faults++ if $type eq 'F'; $errors++ if $type eq 'E';
        push @lookups, $epoch if /getSuggestionsForWord/;
        $loads++ if /Language updated to/; $controllers++ if /\+\+ Init defaults/; $deinits++ if /---- KeyboardViewController/;
    }
}
my (@rows, %pids);
if (open(my $resources, '<', "$folder/resources.csv")) {
    <$resources>;
    while (<$resources>) { chomp; my @f = split /,/; next unless @f >= 5 && $f[2] ne ''; push @rows, \@f; $pids{$f[1]} = 1; }
}
sub seconds { my @p = split /[:.]/, shift; return $p[0] * 60 + $p[1] + ($p[2] // 0) / 100; }

print "run: $folder\n";
print "typed text matches the source: ", ($done{matches} // 'unknown'), "  (produced $done{produced_length} of $done{expected_length} characters, first mismatch: $done{first_mismatch}, unsupported characters: $done{unsupported})\n" if %done;
print "the UI test did not finish\n" unless %done;
if (@keys) {
    my $duration = $keys[-1]{end} - $keys[0]{start};
    my @typing = grep { $_->{kind} !~ /^(switch|shift)$/ } @keys;
    printf "key actions: %d (%d typing, %d picks, %d shift or page switches) in %.0f s = %.2f actions per second\n",
        scalar @keys, scalar(grep { $_->{kind} ne 'pick' } @typing), scalar(grep { $_->{kind} eq 'pick' } @keys), @keys - @typing, $duration, @keys / $duration;
    my @window = grep { $_ >= $keys[0]{start} && $_ <= $keys[-1]{end} + 2 } @lookups;
    printf "suggestion lookups finished while typing: %d = %.2f per key action\n", scalar @window, @window / @keys;
    my (@lags, $without);
    $without = 0;
    my $cursor = 0;
    for my $i (0 .. $#typing) {
        my $from = $typing[$i]{start};
        my $until = $i < $#typing ? $typing[$i + 1]{start} : $from + 5;
        $cursor++ while $cursor < @lookups && $lookups[$cursor] < $from;
        if ($cursor < @lookups && $lookups[$cursor] < $until) { push @lags, ($lookups[$cursor] - $from) * 1000; } else { $without++; }
    }
    my @sorted = sort { $a <=> $b } @lags;
    printf "touch-down to first finished lookup (includes the test's own tap time): p50 %s ms, p90 %s ms, p99 %s ms, max %s ms; %d key actions had no lookup before the next one\n",
        percentile(\@sorted, .5), percentile(\@sorted, .9), percentile(\@sorted, .99), percentile(\@sorted, 1), $without;
}
if (@rows) {
    my @footprints = sort { $a <=> $b } map { $_->[2] } @rows;
    my @typing_rows = @keys ? grep { $_->[0] >= $keys[0]{start} - 1 && $_->[0] <= $keys[-1]{end} + 1 } @rows : @rows;
    printf "extension memory footprint: first %.1f MB, median %s MB, peak %.1f MB, last %.1f MB (%d samples, 1 per second)\n",
        $rows[0][2], percentile(\@footprints, .5), $footprints[-1], $rows[-1][2], scalar @rows;
    if (@typing_rows > 1 && $typing_rows[0][1] == $typing_rows[-1][1]) {
        my $cpu = seconds($typing_rows[-1][4]) - seconds($typing_rows[0][4]);
        my $wall = $typing_rows[-1][0] - $typing_rows[0][0];
        printf "extension CPU time while typing: %.1f s over %.0f s wall = %.0f%% of one core; %.0f ms per key action\n", $cpu, $wall, 100 * $cpu / $wall, 1000 * $cpu / (@keys || 1);
    }
    printf "extension processes seen: %d%s\n", scalar keys %pids, keys %pids > 1 ? "  <-- the keyboard process was replaced during the run" : "";
}
printf "keyboard controllers created: %d, dictionary loads: %d, controllers deallocated: %d; log errors: %d, faults: %d\n", $controllers, $loads, $deinits, $errors, $faults;
print "keyboard elements were read from: $keyboard_root\n" if $keyboard_root;
if (-s "$folder/sample.txt") {
    print "heaviest functions in a 10 s CPU sample taken while typing:\n";
    open(my $sample, '<', "$folder/sample.txt"); my $in = 0; my $shown = 0;
    while (<$sample>) { $in = 1, next if /Sort by top of stack/; next unless $in; last if /^\s*$/ || $shown++ >= 12; print "  ", substr($_, 0, 110) =~ s/^\s+//r; }
}
