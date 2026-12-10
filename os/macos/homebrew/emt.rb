# Homebrew formula for the Earth Metric Time command-line tool and C library.
#
# DRAFT. Installed, tested and uninstalled on macOS 26 from a local tap (os/macos/ci/brew.sh);
# `brew audit --strict` complains as expected.  There is no release tarball yet, so `url` and `sha256` are
# placeholders (TODO(owner): tag v0.1.0, then fill in the tarball's sha256).  To try it from a checkout:
#
#     brew install --build-from-source --HEAD ./os/macos/homebrew/emt.rb
#
class Emt < Formula
  desc "Earth Metric Time: a decimal clock and calendar for the whole Earth"
  homepage "https://earthmetrictime.com"
  url "https://github.com/wrodenbusch/metric-time/archive/refs/tags/v0.1.0.tar.gz" # TODO(owner): no release tag yet
  sha256 "0000000000000000000000000000000000000000000000000000000000000000" # TODO(owner): sha256 of that tarball
  license any_of: ["MIT", "Apache-2.0"]
  head "https://github.com/wrodenbusch/metric-time.git", branch: "main"

  def install
    # the library: static and shared, headers, pkg-config file
    system "make", "-C", "libs/c", "install", "PREFIX=#{prefix}"
    # the tool: binary, man page, bash/zsh/fish completions (libemt is compiled in)
    system "make", "-C", "os/cli", "install", "PREFIX=#{prefix}",
           "MANDIR=#{man}", "DATADIR=#{share}"
    # menu-bar plugin, launchd example and shell helpers, for the user to copy
    pkgshare.install "os/macos/xbar", "os/macos/launchd"
    (pkgshare/"shell").install "os/linux/shell/emt.zsh", "os/linux/shell/emt.bash", "os/linux/shell/emt.fish"
  end

  def caveats
    <<~EOS
      The week-year in a stamp (2026@346.534) is the ISO week-numbering year,
      not always the Gregorian year: 1 January 2027 is 2026@368.

      Setting the clock (emt --set) needs sudo, and macOS will set it back unless
      "Set time and date automatically" is off. Try --dry-run first.

      Shell prompt helpers, a menu-bar plugin for xbar/SwiftBar and a launchd
      example are in #{opt_pkgshare}.
    EOS
  end

  test do
    assert_equal "2026@346.534", shell_output("#{bin}/emt -d 2026-12-10T12:48:57.6Z").strip
    assert_equal "2026-12-10T12:48:57Z", shell_output("#{bin}/emt -I -d 2026@346.534").strip
    assert_equal "2026@368", shell_output("#{bin}/emt -d 2027-01-01 -f date").strip
    assert_match "nothing was changed", shell_output("#{bin}/emt --set 2026@346.534 --dry-run")
    (testpath/"t.c").write <<~C
      #include <emt.h>
      #include <stdio.h>
      int main(void) { char b[EMT_BUFSIZE]; emt_format_stamp(b, sizeof b, 1796906937600000000LL, 3); puts(b); return 0; }
    C
    system ENV.cc, "t.c", "-I#{include}", "-L#{lib}", "-lemt", "-o", "t"
    assert_equal "2026@346.534", shell_output("./t").strip
  end
end
