#!/usr/bin/env perl
# Turns the key names in a touch command into screen points, from a table of the keys on screen as
# keyboard_driver.pl writes it (name, label, x, y, width, height in points).
# Usage: perl place_touches.pl <keys.tsv> '<touches>'      {key} becomes the key's centre, {key+dx,dy} a point that
#                                                         far right and down of it
#        perl place_touches.pl --measured-area <keys.tsv>  prints what video_frames takes after the screen width:
#                                                         field top, keys top, keys bottom, a point on the space bar's face
#        perl place_touches.pl --every-key <keys.tsv>      the same, then a point on every other key's face
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use List::Util qw(min max);

my $wants_area = @ARGV && $ARGV[0] =~ /^--(measured-area|every-key)$/;
my $wants_every_key = $wants_area && shift(@ARGV) eq '--every-key';
my ($keys_path, $touches) = map { utf8::decode($_); $_ } @ARGV;
open(my $table, '<:encoding(UTF-8)', $keys_path) or die "cannot read $keys_path: $!\n";
my (%keys, @keys);
while (my $row = <$table>) {
    chomp $row;
    my ($name, $label, $x, $y, $width, $height) = split /\t/, $row;
    next if $name =~ /^suggestion/;
    my $key = { name => $name, x => $x, y => $y, width => $width, height => $height };
    push @keys, $key;
    $keys{$name} //= $key;
}
die "no space key in $keys_path\n" unless $keys{space};

sub face_point {
    my ($key) = @_;
    return sprintf '%.1f,%.1f', $key->{x} + 8, $key->{y} + $key->{height} / 2;
}

if ($wants_area) {
    my $status_bar_height = 60;
    print join(' ', $status_bar_height, min(map { $_->{y} } @keys), max(map { $_->{y} + $_->{height} } @keys),
        face_point($keys{space}), $wants_every_key ? map { face_point($_) } grep { $_->{name} ne 'space' } @keys : ()), "\n";
    exit;
}

$touches =~ s{\{([^{}+-]+)(?:([+-][\d.]+),([+-]?[\d.]+))?\}}{
    my $key = $keys{$1} // $keys{lc $1} // $keys{uc $1} // $keys{ucfirst lc $1} or die "no key '$1' on screen\n";
    sprintf '%.1f %.1f', $key->{x} + $key->{width} / 2 + ($2 // 0), $key->{y} + $key->{height} / 2 + ($3 // 0)
}ge;
print "$touches\n";
