$ErrorActionPreference = 'Stop'
$task = $env:BENCH_TASK
if ($task -in 'read','missing') {
    $data = [IO.File]::ReadAllBytes('input/hello world.txt')
    [IO.File]::WriteAllBytes('out', $data)
} elseif ($task -eq 'json') {
    $value = Get-Content -Raw -Encoding utf8 input/config.json | ConvertFrom-Json
    $value.build = 7
    [IO.File]::WriteAllText('out', ($value | ConvertTo-Json -Depth 10))
} elseif ($task -eq 'inventory') {
    [string[]]$names = Get-ChildItem -Force -Name input
    [Array]::Sort($names, [StringComparer]::Ordinal)
    [IO.File]::WriteAllText('out', ($names -join "`n") + "`n")
} elseif ($task -eq 'child') {
    $PSNativeCommandUseErrorActionPreference = $false
    $message = & $env:BENCH_PY -I -S input/child.py 'two words' '$(literal)' 2>&1
    [IO.File]::WriteAllText('out', ("{0}:{1}`n" -f $LASTEXITCODE,$message))
}
