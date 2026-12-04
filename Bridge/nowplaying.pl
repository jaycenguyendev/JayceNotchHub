use strict;
use warnings;
use DynaLoader;

my ($library, $function) = @ARGV;
die "usage: nowplaying.pl <dylib> <nph_stream|nph_send>\n" unless $library && $function;

my $handle = DynaLoader::dl_load_file($library, 0) or die DynaLoader::dl_error();
my $symbol = DynaLoader::dl_find_symbol($handle, $function) or die DynaLoader::dl_error();
my $xsub = DynaLoader::dl_install_xsub("main::bridge", $symbol);
&$xsub();
