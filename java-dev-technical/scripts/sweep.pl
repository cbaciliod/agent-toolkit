#!/usr/bin/env perl
# One evidence sweep: every deterministic pattern of references/checks.md in a single process.
# (One process on purpose: with one grep per pattern, a failed fork in Git Bash left a section
# silently empty, which reads as "clean".)
# Usage: perl sweep.pl <project-dir> [file-list]
#   file-list: paths relative to project-dir, one per line (review). Without it, scans everything (scan).
# A hit is a CANDIDATE, never a finding: open the file at that line before reporting it.
# Secret values are redacted. Exit 3 when nothing was read: that is NOT a clean result.
use strict; use warnings; use File::Find; use Cwd 'abs_path';

my ($proj, $list) = @ARGV;
die "usage: sweep.pl <project-dir> [file-list]\n" unless $proj;
$list = abs_path($list) if $list;
chdir $proj or die "NO VERIFICADO: no existe $proj\n";

my $secret = qr/(?:password|passwd|secret|token|api-?key|clave)[\w.-]*"?\s*[:=>]\s*"?/i;
my $sql    = qr/\b(?:select|update|delete|insert|where|order by|from)\b/i;

# [section, check in checks.md, scope, regex]
my @patterns = (
  # --- candidates to BLOCKER ---
  ['SECRETS',       1, 'conf', qr/$secret(?:[^\$"\s\{<]|\$\{[\w.-]+:[^}]+\})/],
  ['SECRETS-JAVA',  1, 'main', qr/(?:password|secret|token|api_?key)\w*\s*=\s*"[^"]+"/i],
  ['LOG-PCI',       1, 'main', qr/\blog(?:ger)?\.(?:trace|debug|info|warn|error)\(.*(?:\bpan\b|cvv|cvc|expir|cardNumber|accountNumber|track2|\bpin\b|toJson|toString\(\)|writeValueAsString|(?:request|response|message|transaction|dto|event)\s*\))|System\.(?:out|err)\.|printStackTrace/i],
  ['PCI-FIELDS',    1, 'main', qr/private\s+(?:final\s+)?(?:String|Integer|Long|char\[\])\s+(?:pan|cvv2?|cvc2?|cardNumber|accountNumber|expir\w*|track[12]\w*|pin\w*)\b/i],
  ['SQL-INJECTION', 2, 'main', qr/"[^"]*$sql[^"]*"\s*\+\s*[a-z]|(?:String\.format|\.formatted)\(.*$sql|$sql.*\.formatted\(|createNativeQuery\(|createStatement\(|JpaSort\.unsafe/],
  ['CRYPTO-TLS',    1, 'main', qr/"(?:MD5|SHA-?1|DES|DESede|AES|RC4)["\/]|\/ECB\/|new Random\(|TrustAll|X509TrustManager|NoopHostnameVerifier|InsecureTrustManagerFactory|ObjectInputStream|(?:enable|activate)DefaultTyping|DocumentBuilderFactory/],
  ['WEB-SECURITY',  1, 'main', qr/permitAll|csrf|\@CrossOrigin|allowedOrigins|\@RequestBody|getStackTrace/],
  ['ACTUATOR',      1, 'conf', qr/include:\s*['"]?\*|include-stacktrace:\s*(?:always|on)|show-values|show-details:\s*always|open-in-view|ddl-auto|allow-bean-definition-overriding/],
  ['MONEY',         3, 'main', qr/\b(?:double|float)\b.*(?:amount|monto|fee|balance|rate|tax)|new BigDecimal\([a-z]|\.setScale\([^,)]*\)|\.divide\(|doubleValue\(\)|replace(?:All)?\(\s*"(?:\.|\\\\\.|,)"/i],
  ['BLOCKING',      4, 'main', qr/\.block(?:First|Last|Optional)?\(|Thread\.sleep|LockSupport\.park|\.toFuture\(\)|\.toIterable\(|\.toStream\(|RestTemplate|\.join\(\)/],
  ['REACTIVE',      4, 'main', qr/\.subscribe\(|Schedulers\.(?:parallel|single|immediate)|Mono\.just\([a-z]\w*\.[a-z]\w*\(|switchIfEmpty\([a-z]|onErrorComplete|onErrorContinue|\.retry(?:When)?\(|ThreadLocal|ThreadContext\.|MDC\./],
  ['TIMEOUT',       4, 'main', qr/WebClient\.(?:create|builder)|new RestTemplate|HttpClient\.(?:create|new)|\.exchangeToMono|\.retrieve\(\)|\.timeout\(/],
  ['TX',            5, 'main', qr/\@Transactional|\@Modifying|REQUIRES_NEW|TransactionTemplate|\@Async/],
  ['MESSAGING',     6, 'main', qr/^\s*\@(?:Broker|Rabbit)\w+|automaticAck|ackMode|basicAck|basicNack|basicReject|convertAndSend|setHeaders/],
  ['SHARED-STATE',  7, 'main', qr/static\s+(?:final\s+)?(?:SimpleDateFormat|DateFormat|Calendar)|new (?:HashMap|ConcurrentHashMap)<|new Thread\(|Executors\.new|CompletableFuture\.(?:run|supply)Async|parallelStream|\bsynchronized\b/],
  ['ERR',           8, 'main', qr/catch\s*\(\s*(?:final\s+)?(?:Exception|Throwable|RuntimeException|InterruptedException)|throw new \w+\(\s*(?:message\w*|e\.getMessage\(\))\s*\)|return null;|\.get\(\);|orElse\(null\)/],
  ['LEAK',          8, 'main', qr/new File(?:Input|Output)Stream|new (?:Buffered|File)(?:Reader|Writer)|Files\.(?:lines|list|walk|newInputStream)|\.getConnection\(\)|prepareStatement\(/],
  # --- SHOULD-FIX / NIT ---
  ['LAYERS',        9, 'main', qr/^import .*\.(?:repositories|entities)\.|^import org\.springframework\.(?:web|http)\./],
  ['DI',            9, 'main', qr/\@Autowired|ApplicationContext\b|\.getBean\(|new Gson\(|new ObjectMapper\(/],
  ['JPA',          10, 'main', qr/^\s*\@Entity|FetchType\.EAGER|\@OneToMany|\@ManyToOne|findAll\(\)|join fetch|nativeQuery/i],
  ['JAVAX',        11, 'main', qr/^import javax\.(?:validation|persistence|servlet|annotation|transaction|xml\.bind|json|inject)/],
  ['DEPS',         11, 'conf', qr/SNAPSHOT|<scope>system|springfox|findbugs|enable-preview/],
  ['TEST-SMELL',   12, 'test', qr/\@Disabled|\@Ignore|Thread\.sleep|assertTrue\(true\)|\bvoid \w*_\w*\(|StepVerifier\.create|\@MockBean|\@SpyBean|lenient\(/],
  ['TODO',         13, 'main', qr/TODO|FIXME|XXX|\@SuppressWarnings|NOSONAR/],
);

my @files;
if ($list) {
  open my $fh, '<', $list or die "NO VERIFICADO: no se pudo leer $list\n";
  while (<$fh>) { s/[\r\n]+$//; push @files, $_ if length && -f $_ }
} else {
  find({ no_chdir => 1, wanted => sub {
    if (-d && m{/(?:target|build|\.git|\.mvn|\.gradle|\.idea|node_modules)$}) { $File::Find::prune = 1; return }
    push @files, s{^\./}{}r if -f && /\.(?:java|ya?ml|properties|gradle|kts)$|pom\.xml$/;
  } }, '.');
}

my (%hits, %n, $unread);
for my $f (sort @files) {
  my $scope = $f =~ m{(?:^|/)src/test/.*\.java$} ? 'test' : $f =~ /\.java$/ ? 'main'
            : $f =~ /\.(?:ya?ml|properties|gradle|kts)$|pom\.xml$/ ? 'conf' : next;
  my $fh;
  unless (open $fh, '<', $f) { print "NO LEIDO: $f\n"; $unread++; next }
  $n{$scope}++;
  while (my $line = <$fh>) {
    $line =~ s/[\r\n]+$//;
    next if $scope ne 'conf' && $line =~ m{^\s*(?://|\*|/\*)} && $line !~ /TODO|FIXME/;
    next if $line =~ /id-token:|secrets:\s*inherit|\$\{\{\s*secrets\./;   # GitHub Actions, not a value
    for my $p (@patterns) {
      next unless $p->[2] eq $scope && $line =~ $p->[3];
      (my $shown = $line) =~ s/^\s+//;
      $shown =~ s/($secret(?:\$\{[\w.-]+:)?)[^"}\s<]+/$1***/g;
      $shown =~ s/\b(\d{6})\d{3,9}(\d{4})\b/$1******$2/g;
      push @{ $hits{$p->[0]} }, "$f:$.: " . substr($shown, 0, 200);
    }
  }
  close $fh;
}

printf "# archivos leidos: main=%d test=%d config=%d\n", map { $n{$_} // 0 } qw(main test conf);
for my $p (@patterns) {
  my @h = @{ $hits{$p->[0]} // [] };
  printf "\n##### %s (check %d) hits=%d\n", $p->[0], $p->[1], scalar @h;
  print "$_\n" for @h;
}
if ($unread || !%n) { print "\nNO VERIFICADO: hay archivos sin leer o la lista estaba vacia\n"; exit 3 }
