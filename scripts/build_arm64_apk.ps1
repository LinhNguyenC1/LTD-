$proj = Split-Path -Parent $PSScriptRoot
$drv = $null
foreach ($c in @('Z','Y','X','W','V','U')) {
	if (-not (Test-Path "${c}:")) {
		$drv = "${c}:"
		break
	}
}
if (-not $drv) {
	Write-Error "No free drive letter for subst."
	exit 1
}
subst $drv $proj
try {
	Set-Location "${drv}\"
	$args_list = @('build','apk','--release','--split-per-abi','--no-pub')
	if (Test-Path "${drv}\.env") {
		$args_list += '--dart-define-from-file=.env'
	}
	& flutter @args_list
} finally {
	Set-Location C:\
	subst $drv /d | Out-Null
}
