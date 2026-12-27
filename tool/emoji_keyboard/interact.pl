#!/usr/bin/env perl
# Touches the screen of an iOS simulator through Xcode's device interaction tools and keeps, after every step, the
# screenshot and the screen tree. Runs on a Mac with Xcode.
# Usage, from a guest: ssh builder perl - <simulator> <output folder> <step>... < interact.pl
#
# Steps:
#   <command>              a raw interaction command: `t x y` tap, `t x y <seconds>` hold, `t x1 y1 f x2 y2 <seconds>`
#                          swipe, `w <seconds>` wait; several in one step run with no screen read between them
#   tap:<label>            tap the middle of the first element whose label is <label> (from the last screen tree)
#   hold:<label>:<sec>     hold it
#   burst:<label>:<sec>    hold it while screenshots are taken every 0.4 s (<name>-held-<n>.png); when iOS answers
#                          with its first-time tip about skin tones, the tip is kept as <name>-tip, dismissed, and
#                          the hold made again. <label> may be several, a|b (the first on screen), or @x,y, a point.
#   clear                  tap the search field's clear button, if it shows
#   tone:<n>               tap option n of the skin-tone menu that the last burst opened (0 the plain emoji, 1 to 5
#                          the tones, light to dark), placed as measured over a key in the middle of the panel
#   type:<text>            tap the key of each character, with shift first for a capital the page lacks
#   emoji                  open the emoji keyboard from the letters (its key under the keyboard), unless it is open
#   results                drag the search results strip until it ends and write every result, left to right, to
#                          <name>.results (one per line), plus the tree of each position (<name>-<n>.txt)
# A step may start with `<name>=` to name its files and take a full screenshot; otherwise only its tree is kept,
# numbered.
#
# After every step it prints one tab-separated line: step number, name, step, the focused field's text, the times (Unix,
# in seconds) the step began and ended, and for `results` their count and the results; and writes
# <output folder>/<name>.txt (the tree: type, frame in points, identifier, label, value per line) and, for a named
# step, <name>.png.
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use IPC::Open2;
use JSON::PP;
use File::Copy qw(copy);
use POSIX ();
use Time::HiRes ();

my @arguments = map { utf8::decode($_); $_ } @ARGV;
my ($device, $output_directory, @steps) = @arguments;
die "usage: interact.pl <simulator> <output folder> <step>...\n" unless @steps;

my $json = JSON::PP->new->utf8;
my $bridge_pid = open2(my $from_bridge, my $to_bridge, 'xcrun', 'mcpbridge');
binmode $from_bridge, ':raw';
binmode $to_bridge, ':raw';
my $request_count = 0;

sub request {
    my ($method, $parameters) = @_;
    my $id = ++$request_count;
    print {$to_bridge} $json->encode({ jsonrpc => '2.0', id => $id, method => $method, params => $parameters }), "\n";
    $to_bridge->flush;
    while (my $line = <$from_bridge>) {
        my $response = $json->decode($line);
        next unless defined $response->{id} && $response->{id} == $id;
        die "$method failed: " . $json->encode($response->{error}) . "\n" if $response->{error};
        return $response->{result};
    }
    die "Xcode's interaction bridge closed during $method\n";
}

sub call_tool {
    my ($name, $arguments) = @_;
    my $result = $json->decode(request('tools/call', { name => $name, arguments => $arguments })->{content}[0]{text});
    die "$name failed: $result->{data}\n" if ($result->{type} // '') eq 'error';
    return $result;
}

request('initialize', { protocolVersion => '2024-11-05', capabilities => {}, clientInfo => { name => 'emoji_capture', version => '1' } });
print {$to_bridge} $json->encode({ jsonrpc => '2.0', method => 'notifications/initialized', params => {} }), "\n";
$to_bridge->flush;

# A run that was stopped leaves its session open, and the device takes no other until it is ended.
my $session = eval { call_tool('DeviceInteractionStartSession', { deviceIdentifier => $device, sessionIdentifier => "Emoji Capture $$ " . time }) };
if (!$session && $@ =~ /in use by a different session with key '([^']+)'/) {
    call_tool('DeviceInteractionEndSession', { interactionSessionKey => $1 });
    $session = call_tool('DeviceInteractionStartSession', { deviceIdentifier => $device, sessionIdentifier => "Emoji Capture $$ " . time . ' again' });
}
die $@ unless $session;
$session = $session->{interactionSessionKey};
END {
    if ($session) {
        eval { call_tool('DeviceInteractionEndSession', { interactionSessionKey => $session }) };
    }
}

# The interaction tool's own screenshot is one pixel per point; simctl's has every pixel. simctl cannot write into a
# folder shared with the guest, so the picture is taken beside it and copied in.
sub full_screenshot {
    my ($file) = @_;
    my $staging = `mktemp -d`;
    chomp $staging;
    system("xcrun simctl io '$device' screenshot '$staging/screenshot.png' >/dev/null 2>&1") == 0 && copy("$staging/screenshot.png", $file)
        or warn "no screenshot for $file\n";
    system('rm', '-rf', $staging);
}

my $frame = qr/\{\{([-\d.]+), ([-\d.]+)\}, \{([\d.]+), ([\d.]+)\}\}/;

sub interact {
    my ($command, $name, $with_screenshot) = @_;
    my $result = call_tool('DeviceInteractionSynthesize', { interactSessionKey => $session, interactionCommand => $command });
    full_screenshot("$output_directory/$name.png") if $with_screenshot;
    copy($result->{hierarchyPath}, "$output_directory/$name.txt") or die "cannot keep the screen tree: $!\n" if defined $name;
    open(my $hierarchy, '<:encoding(UTF-8)', $result->{hierarchyPath}) or die "cannot read the screen tree: $!\n";
    local $/;
    return scalar <$hierarchy>;
}

sub element_center {
    my ($screen, $label, $kind) = @_;
    for my $line (split /\n/, $screen) {
        next unless $line =~ /label: '\Q$label\E'/;
        next if $kind && $line !~ /^ *$kind, /;
        my ($x, $y, $width, $height) = $line =~ $frame or next;
        return sprintf '%.1f %.1f', $x + $width / 2, $y + $height / 2;
    }
    return undef;
}

sub center_of { my ($screen, $label) = @_; return element_center($screen, $label) // die "nothing labelled '$label' on screen\n"; }

sub identified_center {
    my ($screen, $identifier) = @_;
    my ($x, $y, $width, $height) = $screen =~ /$frame, identifier: '\Q$identifier\E'/ or die "no '$identifier' on screen\n";
    return sprintf '%.1f %.1f', $x + $width / 2, $y + $height / 2;
}

# The key under the keyboard on the left (emoji, or the letters' key on the emoji keyboard); its label comes and goes.
sub lower_left_button {
    my ($screen) = @_;
    for my $line (split /\n/, $screen) {
        my ($x, $y, $width, $height) = $line =~ /^ *Button, $frame/ or next;
        return sprintf '%.1f %.1f', $x + $width / 2, $y + $height / 2 if $x < 100 && $y > 780;
    }
    die "no key under the keyboard on the left\n";
}

sub focused_text {
    my ($screen) = @_;
    my ($text) = $screen =~ /^ *(?:TextField|TextView|SearchField|SecureTextField), $frame(?:, identifier: '[^']*')?(?:, label: '[^']*')?, value: (.*?), Keyboard Focused/ms
        ? $5 : '';
    return $text;
}

sub escape { my ($text) = @_; $text =~ s/\\/\\\\/g; $text =~ s/\t/\\t/g; $text =~ s/\n/\\n/g; return $text; }

# The cells of the results strip on screen, left to right.
sub strip_cells {
    my ($screen) = @_;
    my @cells;
    for my $line (split /\n/, $screen) {
        my ($x, $y, $width, $height, $rest) = $line =~ /^ *Cell, $frame(.*)$/ or next;
        my ($label) = $rest =~ /label: '(.*?)', hitPoint/;
        push @cells, { x => $x, label => $label // '' };
    }
    return sort { $a->{x} <=> $b->{x} } @cells;
}

# How far the strip moved between two screens: the distance that lines up the most cells with the same emoji.
sub strip_movement {
    my ($before, $after) = @_;
    my ($best, $best_count) = (undef, 0);
    for my $old (@$before) {
        for my $new (grep { $_->{label} eq $old->{label} } @$after) {
            my $distance = $old->{x} - $new->{x};
            my $count = grep { my $o = $_; grep { $_->{label} eq $o->{label} && abs($o->{x} - $distance - $_->{x}) < 2 } @$after } @$before;
            ($best, $best_count) = ($distance, $count) if $count > $best_count || ($count == $best_count && defined $best && $distance < $best);
        }
    }
    return $best;
}

sub collect_results {
    my ($screen, $name) = @_;
    my @cells = strip_cells($screen);
    return ($screen) unless @cells && length $cells[0]{label};
    my $pitch = @cells > 1 ? $cells[1]{x} - $cells[0]{x} : 53;
    my ($origin, $offset, %result_at) = ($cells[0]{x}, 0);
    my $record = sub { $result_at{ int(($_->{x} + $offset - $origin) / $pitch + 0.5) } = $_->{label} for @_ };
    $record->(@cells);
    for my $drag (1 .. 60) {
        $screen = interact('t 350 564.5 f 85 564.5 1', "$name-$drag");
        my @moved = strip_cells($screen);
        my $movement = strip_movement(\@cells, \@moved);
        die "the results strip changed while it was dragged\n" unless defined $movement;
        last if $movement < 1;
        $offset += $movement;
        $record->(@moved);
        @cells = @moved;
    }
    my @indices = sort { $a <=> $b } keys %result_at;
    die "a gap in the results strip\n" if @indices && $indices[-1] - $indices[0] + 1 != @indices;
    # A strip with fewer results than it has room for keeps blank cells after them.
    return ($screen, grep { length } map { $result_at{$_} } @indices);
}

# Where iOS 27.2 draws the skin-tone menu's options, from the held key's middle (iPhone 18 Pro, a key 164 pt from the left).
sub tone_option {
    my ($key, $option) = @_;
    my $x = $key->{x} + $key->{width} / 2 + ($option == 0 ? -119 : -60.5 + 44 * ($option - 1));
    return sprintf '%.1f %.1f', $x, $key->{y} - 46;
}

# The frame of the first element with one of the labels, tried in order.
sub element_frame {
    my ($screen, @labels) = @_;
    for my $label (@labels) {
        my ($x, $y, $width, $height) = $screen =~ /$frame, (?:identifier: '[^']*', )?label: '\Q$label\E'/ or next;
        return { x => $x, y => $y, width => $width, height => $height };
    }
    die "nothing labelled '@labels' on screen\n";
}

# Holds a key while screenshots are taken every 0.4 s.
sub burst {
    my ($key, $seconds, $name) = @_;
    my $command = sprintf 't %.1f %.1f %s', $key->{x} + $key->{width} / 2, $key->{y} + $key->{height} / 2, $seconds;
    my $child = fork // die "cannot fork: $!\n";
    if ($child == 0) {
        for my $shot (1 .. int($seconds / 0.4) + 3) {
            select(undef, undef, undef, 0.4);
            full_screenshot("$output_directory/$name-held-$shot.png");
        }
        POSIX::_exit(0);
    }
    my $screen = interact($command, $name, 0);
    waitpid($child, 0);
    return $screen;
}

mkdir $output_directory unless -d $output_directory;
my $held_key;
my $screen = interact('w 0.1', '00-start');
my $step_number = 0;
for my $step (@steps) {
    $step_number++;
    my $name = sprintf '%02d', $step_number;
    my $is_named = 0;
    ($name, $step, $is_named) = ("$name-$1", $2, 1) if $step =~ /^([\w-]+)=(.*)$/s;
    my $output = '';
    my $began = Time::HiRes::time();
    if ($step =~ /^tap:(.+)$/s) {
        $screen = interact('t ' . center_of($screen, $1), $name, $is_named);
    } elsif ($step =~ /^hold:(.+):([\d.]+)$/s) {
        $screen = interact('t ' . center_of($screen, $1) . " $2", $name, $is_named);
    } elsif ($step =~ /^burst:(.+):([\d.]+)$/s) {
        my ($label, $seconds) = ($1, $2);
        $held_key = $label =~ /^@([\d.]+),([\d.]+)$/ ? { x => $1 - 16, y => $2 - 16, width => 32, height => 32 } : element_frame($screen, split /\|/, $label);
        $screen = burst($held_key, $seconds, $name);
        if ($screen =~ /label: 'Emoji alternates picker image'/) {
            copy("$output_directory/$name.txt", "$output_directory/$name-tip.txt");
            full_screenshot("$output_directory/$name-tip.png");
            interact('t ' . center_of($screen, 'OK') . ' w 1');
            $screen = burst($held_key, $seconds, $name);
        }
        full_screenshot("$output_directory/$name.png") if $is_named;
    } elsif ($step eq 'clear') {
        my $point = element_center($screen, 'Clear text');
        $screen = interact($point ? "t $point" : 'w 0.1', $name, $is_named);
    } elsif ($step =~ /^type:(.+)$/s) {
        my @characters = split //, $1;
        for my $index (0 .. $#characters) {
            my $character = $characters[$index];
            my $point = $character eq ' ' ? identified_center($screen, 'space') : element_center($screen, $character, 'Key');
            unless ($point) {
                die "no key '$character' on this page\n" if lc $character eq uc $character;
                $screen = interact('t ' . identified_center($screen, 'shift'));
                $point = element_center($screen, $character, 'Key') // die "no key '$character' on either page\n";
            }
            $screen = interact("t $point", $index == $#characters ? $name : undef, $index == $#characters && $is_named);
        }
    } elsif ($step =~ /^tone:(\d)$/) {
        die "no burst opened a menu\n" unless $held_key;
        $screen = interact('t ' . tone_option($held_key, $1), $name, $is_named);
    } elsif ($step eq 'emoji') {
        $screen = interact('t ' . lower_left_button($screen) . ' w 1', $name, $is_named) unless $screen =~ /placeholderValue: 'Search Emoji'/;
    } elsif ($step eq 'results') {
        my @results;
        ($screen, @results) = collect_results($screen, $name);
        open(my $list, '>:encoding(UTF-8)', "$output_directory/$name.results") or die "cannot write results: $!\n";
        print {$list} "$_\n" for @results;
        close $list;
        $output = "\t" . scalar(@results) . "\t" . join('', @results);
        full_screenshot("$output_directory/$name.png") if $is_named;
    } else {
        $screen = interact($step, $name, $is_named);
    }
    print join("\t", $step_number, $name, $step, escape(focused_text($screen)), sprintf('%.3f', $began), sprintf('%.3f', Time::HiRes::time())), "$output\n";
}
