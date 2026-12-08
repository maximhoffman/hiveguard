# typed: false
# frozen_string_literal: true

# Canonical Homebrew formula for hiveguard.
# The CI workflow (.github/workflows/bump-tap.yml) fills the url and sha256 from
# the pushed tag and publishes the result to the tap repo (maximhoffman/
# homebrew-hiveguard) as Formula/hiveguard.rb. Do not edit url/sha256 by hand.
class Hiveguard < Formula
  desc "Supply-chain safety for local dev on macOS — OSV scans + install-time gating"
  homepage "https://github.com/maximhoffman/hiveguard"
  url "__URL__"
  sha256 "__SHA256__"
  license "MIT"

  depends_on "jq"
  depends_on "osv-scanner"
  depends_on "python@3.14"

  def install
    # Ship the whole toolkit into libexec, preserving the bin/ layout the
    # dispatcher expects (it resolves siblings by path and its repo root as
    # the parent of its own directory). install.sh is there for
    # `hiveguard configure`, which runs its setup steps (the sandbox here
    # cannot write to $HOME, and `brew upgrade` asks nothing).
    libexec.install "bin", "share", "launchd", "install.sh", "README.md", "LICENSE"

    # Install-method marker + version, read by `hiveguard version`, doctor, and
    # the brew-aware `hiveguard update`.
    (libexec/"VERSION").write "version=#{version}\nmethod=brew\n"

    # Entry point: a wrapper that runs the real dispatcher with the dependency's
    # python3 on PATH (the report generation uses python3). $0 inside the real
    # script is the stable libexec path, which the resolver handles directly.
    (bin/"hiveguard").write_env_script libexec/"bin/hiveguard",
      PATH: "#{Formula["python@3.14"].opt_bin}:$PATH"
    bin.install_symlink "hiveguard" => "hvg"
  end

  def caveats
    <<~EOS
      One step left — run:
          hiveguard configure
        It downloads hiveguard's list of compromised packages, offers to connect the
        shell guard, to add hiveguard's rules to your AI coding agents, and to
        schedule the daily scan. `hiveguard doctor` reminds you until it has run.

      Before `brew uninstall hiveguard`, run `hiveguard schedule off` and
      `hiveguard mark clear`: the daily-scan agent and the Finder tags are not
      managed by Homebrew.

      Migrating from the git install? `hiveguard doctor --fix` removes the old
      ~/bin links and a stale daily-scan agent; ~/.hiveguard carries over.

      Strict mode (off by default; `hiveguard strict on`) makes a project the
      daily scan flagged red refuse to run or build in the terminal. It cannot
      stop an IDE Run button or a process that is already running.

      Optional extras:
        brew install gh                 # richer `hiveguard brew` changelogs
        brew install terminal-notifier  # desktop alerts on findings
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/hiveguard version")
    system bin/"hiveguard", "help"
  end
end
