#!/usr/bin/env perl
# Reads what measure_caret_mode.sh recorded for one keyboard and prints one tab-separated row per experiment:
# how long the space bar looked pressed, when the key labels began to fade after the press, how long the fade took, the colours while
# the keys are blank, where the caret went, when the labels returned, and the field's text at the end.
# Times are seconds, bounded by the video's frame rate (about 0.017 s); positions are points.
# Only the first touch of an experiment is measured; later ones show in the text.
# Usage: perl summarize_frames.pl <experiments.tsv> <results folder>
#        perl summarize_frames.pl --compare <reference summary.tsv> <summary.tsv>   prints where the two differ
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use List::Util qw(min max first);

my @columns = qw(experiment kind text pressed_at pressed_look_for labels_fade_after fade_out_half fade_out blank_for fade_in
    key_face_blank background_blank key_face_rest caret_x_start caret_x_furthest caret_x_end caret_y_start caret_y_furthest
    caret_y_end caret_moves_from caret_moves_until);

sub read_table {
    my ($path) = @_;
    open(my $file, '<:encoding(UTF-8)', $path) or return;
    chomp(my @lines = <$file>);
    my @names = split /\t/, shift(@lines) // '';
    return map { my %row; @row{@names} = split /\t/, $_, -1; \%row } @lines;
}

if (@ARGV && $ARGV[0] eq '--compare') {
    my (undef, $reference_path, $own_path) = @ARGV;
    my %reference = map { $_->{experiment} => $_ } read_table($reference_path);
    my %tolerance = (pressed_look_for => 0.04, labels_fade_after => 0.04, fade_out => 0.05, fade_out_half => 0.035, blank_for => 0.08, fade_in => 0.05);
    my $differing = 0;
    for my $own (read_table($own_path)) {
        my $expected = $reference{ $own->{experiment} } or next;
        my @differences;
        for my $column (grep { $_ ne 'pressed_at' } @columns[2 .. $#columns]) {
            my ($wanted, $got) = ($expected->{$column} // '', $own->{$column} // '');
            next if $wanted eq $got;
            my $is_number = $wanted =~ /^-?[\d.]+$/ && $got =~ /^-?[\d.]+$/;
            # A caret a keyboard extension moves lands on whole characters; the one iOS moves floats.
            my $allowed = $column =~ /^caret_[xy]/ ? 10 : $column =~ /^caret_moves/ ? 0.15 : $tolerance{$column} // 0;
            next if $is_number && abs($wanted - $got) <= $allowed;
            push @differences, "$column: reference $wanted, here $got";
        }
        next unless @differences;
        $differing++;
        print "$own->{experiment} differs:\n", map { "  $_\n" } @differences;
    }
    print "$differing experiments differ from the reference\n";
    exit;
}

my ($experiments_path, $results_directory) = @ARGV;
die "usage: summarize_frames.pl <experiments.tsv> <results folder>\n" unless defined $results_directory;

sub luminance {
    my ($colour) = @_;
    my ($red, $green, $blue) = map { hex } $colour =~ /^#(..)(..)(..)$/ or return 0;
    return ($red * 299 + $green * 587 + $blue * 114) / 1000;
}

sub colour_distance {
    my @a = map { hex } $_[0] =~ /^#(..)(..)(..)$/;
    my @b = map { hex } $_[1] =~ /^#(..)(..)(..)$/;
    return abs($a[0] - $b[0]) + abs($a[1] - $b[1]) + abs($a[2] - $b[2]);
}

sub format_seconds { return defined $_[0] ? sprintf('%.3f', $_[0]) : ''; }

print join("\t", @columns), "\n";
open(my $experiments, '<:encoding(UTF-8)', $experiments_path) or die "cannot read $experiments_path: $!\n";
while (my $line = <$experiments>) {
    chomp $line;
    next if $line =~ /^(#|$)/;
    my ($experiment, undef, $kind) = split /\t/, $line;
    my @frames = read_table("$results_directory/$experiment/frames.tsv") or next;
    my %summary = (experiment => $experiment, kind => $kind);
    if (open(my $steps, '<:encoding(UTF-8)', "$results_directory/$experiment/steps.tsv")) {
        my @steps = <$steps>;
        chomp @steps;
        $summary{text} = (split /\t/, $steps[-1] // '', -1)[3] // '';
    }
    my ($space_column) = grep { /^at_/ } sort keys %{ $frames[0] };
    my @key_columns = grep { /^at_/ } keys %{ $frames[0] };
    for my $frame (@frames) {
        my $face = luminance($frame->{frequent_colour});
        # How far the labels stand out from the key faces: dark labels in light appearance, bright ones in dark.
        $frame->{contrast} = max($face - $frame->{darkest_luminance}, $frame->{brightest_luminance} - $face);
    }
    my $rest_contrast = $frames[0]{contrast};
    my $blank_contrast = min(map { $_->{contrast} } @frames);
    my $has_blanked = $rest_contrast - $blank_contrast > 40;
    $_->{blankness} = $has_blanked ? ($rest_contrast - $_->{contrast}) / ($rest_contrast - $blank_contrast) : 0 for @frames;
    $summary{key_face_rest} = $frames[0]{frequent_colour};

    if ($kind eq 'still') {
        # The middle one of the screenshots taken while blank is clear of the fades at both ends.
        my @blank_shots = grep { $_->{blankness} >= 0.96 } @frames;
        if (my $blank = $blank_shots[$#blank_shots / 2]) {
            my %faces;
            $faces{ $blank->{$_} }++ for @key_columns;
            @summary{qw(key_face_blank background_blank)} = @{$blank}{qw(frequent_colour second_colour)};
            # In place of a text, the face colours of the keys while blank: every colour a twentieth of the keys or more show.
            $summary{text} = join(' ', grep { $faces{$_} * 20 >= @key_columns } sort { $faces{$b} <=> $faces{$a} || $a cmp $b } keys %faces);
        }
    } else {
        my $rest_space = $frames[0]{$space_column};
        my $pressed = first { colour_distance($_->{$space_column}, $rest_space) > 30 } @frames;
        my $pressed_at = $pressed ? $pressed->{time} : undef;
        $summary{pressed_at} = format_seconds($pressed_at);
        my @after_press = grep { defined $pressed_at && $_->{time} >= $pressed_at } @frames;
        my $unpressed = first { colour_distance($_->{$space_column}, $pressed->{$space_column}) > 30 } @after_press;
        $summary{pressed_look_for} = format_seconds($unpressed->{time} - $pressed_at) if $unpressed;
        my $fade_start = first { $_->{blankness} > 0.04 } @after_press;
        if ($fade_start) {
            my @fading = grep { $_->{time} >= $fade_start->{time} } @after_press;
            my $half = first { $_->{blankness} >= 0.5 } @fading;
            my $blank = first { $_->{blankness} >= 0.96 } @fading;
            my $fade_from = $fade_start->{time};
            $summary{labels_fade_after} = format_seconds($fade_start->{time} - $pressed_at);
            if ($blank) {
                $summary{fade_out_half} = format_seconds($half->{time} - $fade_from);
                $summary{fade_out} = format_seconds($blank->{time} - $fade_from);
                my @blank_frames = grep { $_->{time} >= $blank->{time} } @fading;
                my $return_start = first { $_->{blankness} < 0.96 } @blank_frames;
                my @settled = grep { !$return_start || $_->{time} < $return_start->{time} } @blank_frames;
                @summary{qw(key_face_blank background_blank)} = @{ $settled[-1] }{qw(frequent_colour second_colour)};
                if ($return_start) {
                    my $back = first { $_->{time} >= $return_start->{time} && $_->{blankness} <= 0.04 } @blank_frames;
                    $summary{blank_for} = format_seconds($return_start->{time} - $blank->{time});
                    $summary{fade_in} = format_seconds($back->{time} - $return_start->{time}) if $back;
                }
                my $until = $return_start ? $return_start->{time} : $frames[-1]{time};
                my @seen = grep { $_->{caret_pixels} > 0 && $_->{time} <= $until } @frames;
                my @at_rest = grep { $_->{time} <= $fade_start->{time} } @seen;
                my @during = grep { $_->{time} >= $fade_start->{time} } @seen;
                if (@at_rest && @during) {
                    for my $axis (qw(x y)) {
                        my $start = $at_rest[-1]{"caret_$axis"};
                        my ($furthest) = sort { abs($b - $start) <=> abs($a - $start) } map { $_->{"caret_$axis"} } @during;
                        $summary{"caret_${axis}_start"} = $start;
                        $summary{"caret_${axis}_furthest"} = $furthest;
                    }
                    my @moved = grep { abs($_->{caret_x} - $summary{caret_x_start}) > 0.7 || abs($_->{caret_y} - $summary{caret_y_start}) > 0.7 } @during;
                    if (@moved) {
                        my ($last_x, $last_y, $last_change) = ($moved[0]{caret_x}, $moved[0]{caret_y}, $moved[0]{time});
                        for my $frame (@moved) {
                            next if abs($frame->{caret_x} - $last_x) <= 0.7 && abs($frame->{caret_y} - $last_y) <= 0.7;
                            ($last_x, $last_y, $last_change) = ($frame->{caret_x}, $frame->{caret_y}, $frame->{time});
                        }
                        $summary{caret_moves_from} = format_seconds($moved[0]{time} - $pressed_at);
                        $summary{caret_moves_until} = format_seconds($last_change - $pressed_at);
                    }
                    # Where the caret settled, read once the labels are back and before a later tap types.
                    my ($settled_caret) = grep { $_->{caret_pixels} > 0 && $_->{time} >= $until && $_->{time} <= $until + 0.45 } reverse @frames;
                    $settled_caret //= $during[-1];
                    @summary{qw(caret_x_end caret_y_end)} = @{$settled_caret}{qw(caret_x caret_y)};
                }
            }
        }
    }
    print join("\t", map { $summary{$_} // '' } @columns), "\n";
}
