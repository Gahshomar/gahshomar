# Homebrew formula for the `gahshomar` command on macOS (and Linux):
#   brew tap gahshomar/gahshomar https://github.com/Gahshomar/gahshomar
#   brew install --HEAD gahshomar
# It builds from source, so no Apple signing is needed. On a Mac it shows the events saved in
# the Gahshomar Mac app. CI (cli.yml) installs and tests it from the commit being checked.
class Gahshomar < Formula
  desc "Persian (Shamsi) and Gregorian dates and your yearly events in the terminal"
  homepage "https://gahshomar.org"
  license "MIT"
  head "https://github.com/Gahshomar/gahshomar.git", branch: "master"

  depends_on "rust" => :build

  def install
    system "cargo", "install", *std_cargo_args(path: "linux/cli")
  end

  test do
    ENV["GAHSHOMAR_TODAY"] = "2026-12-18"
    assert_equal "27 Azar 1405", shell_output("#{bin}/gahshomar --lang en panel").strip
    assert_match "March 21, 2026", shell_output("#{bin}/gahshomar --lang en convert 1405-01-01")
  end
end
