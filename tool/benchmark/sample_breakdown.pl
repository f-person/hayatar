#!/usr/bin/perl
# Share of main-thread samples spent inside each component (inclusive; components can nest in one another).
#   perl sample_breakdown.pl <output of the macOS `sample` tool>...
use strict; use warnings;
my @components = (
    ['idle (waiting for events)', qr/^mach_msg2_trap|^__ulock_wait|^__psynch|^__workq/],
    ['image loading (dyld, dlopen)', qr{^dyld4::|^dlopen}],
    ['keyboard viewDidLoad', qr/KeyboardViewController\.viewDidLoad/],
    ['dictionary and Hunspell', qr/Hunspell|SpellChecker|loadDictionary|HashMgr|AffixMgr/],
    ['any emoji keyboard code', qr/Emoji/],
    ['SwiftUI view graph', qr/ViewGraph|_UIHostingView|GraphHost/],
    ['text shaping and fonts', qr/\(in CoreText\)|\(in libFontParser|\(in UIFoundation\)/],
    ['drawing and commit (Core Animation)', qr/CA::Transaction::commit/],
    ['sound and haptics', qr/Haptic|Feedback|AudioServices/],
);
for my $file (@ARGV) {
    open my $in, '<', $file or die "$file: $!\n";
    my ($inside, $total, %count, %depth) = (0, 0);
    while (<$in>) {
        if (/^([ +!:|]*)(\d+) Thread_\S+.*(?:main-thread|Main Thread)/) { $inside = 1; $total = $2; next }
        next unless $inside;
        last if /^\s*$|\d+ Thread_\S+/;
        next unless /^([ +!:|]*)(\d+) (.*)/;
        my ($level, $samples, $symbol) = (length $1, $2, $3);
        for my $component (@components) {
            my ($name, $pattern) = @$component;
            next if defined $depth{$name} && $level > $depth{$name};
            delete $depth{$name};
            if ($symbol =~ $pattern) { $count{$name} += $samples; $depth{$name} = $level }
        }
    }
    print "$file: $total main-thread samples (about 1 ms each)\n";
    printf "  %-38s %5d  %5.1f%%\n", $_->[0], $count{$_->[0]} // 0, $total ? 100 * ($count{$_->[0]} // 0) / $total : 0 for @components;
}
