#!/usr/bin/env perl
# Prints one row per experiment of a caret-selection run: what the field held in the end and how its selection got
# there. Usage: perl summarize.pl <results folder>
# Columns: experiment, final selection as <start>+<length>, the selected text, the text if the run changed it, and
# the trace: every change of the selection as <seconds after the first finger went down>:<start>+<length>.
use strict;
use warnings;

my ($results) = @ARGV;
print join("\t", qw(experiment final selected text_if_changed trace)), "\n";
for my $folder (sort { (stat "$a/selection.tsv")[9] <=> (stat "$b/selection.tsv")[9] } grep { -f "$_/selection.tsv" } glob("$results/*")) {
    my ($name) = $folder =~ m{([^/]+)$};
    open(my $start_file, '<', "$folder/start.txt") or next;
    chomp(my $start = <$start_file> // 0);
    open(my $table, '<:encoding(UTF-8)', "$folder/selection.tsv") or next;
    my (@trace, $first_text, $text, $final);
    while (my $row = <$table>) {
        chomp $row;
        my ($seconds, $location, $length, $marked, $row_text) = split /\t/, $row, -1;
        $first_text //= $row_text;
        $text = $row_text;
        $final = [$location, $length];
        push @trace, sprintf('%.2f:%d+%d', $seconds - $start, $location, $length) if $seconds >= $start;
    }
    next unless $final;
    my $unescaped = $text;
    $unescaped =~ s/\\n/\n/g;
    my $utf16 = pack 'v*', map { $_ > 0xFFFF ? (0xD800 + (($_ - 0x10000) >> 10), 0xDC00 + (($_ - 0x10000) & 0x3FF)) : $_ } map { ord } split //, $unescaped;
    my $selected = substr($utf16, $final->[0] * 2, $final->[1] * 2);
    my @code_units = unpack 'v*', $selected;
    my $selected_text = '';
    while (@code_units) {
        my $unit = shift @code_units;
        $unit = 0x10000 + (($unit - 0xD800) << 10) + (shift(@code_units) - 0xDC00) if $unit >= 0xD800 && $unit < 0xDC00 && @code_units;
        $selected_text .= chr $unit;
    }
    $selected_text =~ s/\n/\\n/g;
    binmode STDOUT, ':encoding(UTF-8)';
    print join("\t", $name, "$final->[0]+$final->[1]", $selected_text, $text eq $first_text ? '' : $text, join(' ', @trace)), "\n";
}
