# Installs the test package of a windows.yml run (none given: the last green one on master) and builds the driver.
param([string]$run)
if (!$run) { $run = gh api "repos/$env:GH_REPO/actions/workflows/windows.yml/runs?branch=master&status=success&per_page=1" --jq '.workflow_runs[0].id' }
"package from run $run"
$id = gh api "repos/$env:GH_REPO/actions/runs/$run/artifacts?per_page=100" --jq '.artifacts[]|select(.name=="windows-msix").id'
cmd /c "gh api repos/%GH_REPO%/actions/artifacts/$id/zip > msix.zip"
Expand-Archive msix.zip packages
Import-Certificate -FilePath packages/gahshomar-test-certificate.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople | Out-Null
Add-AppxPackage -Path (Get-ChildItem packages -Filter '*_ARM64.msix')[0].FullName
$pkg = Get-AppxPackage -Name Gahshomar.GahshomarPersianCalendar
"$($pkg.Version) $($pkg.Architecture)"
"GAHSHOMAR_AUMID=$($pkg.PackageFamilyName)!App" | Out-File -Append $env:GITHUB_ENV
dotnet build .github/scripts/widgets-board -o driver -clp:ErrorsOnly
