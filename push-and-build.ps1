# 维兰德 iPad 应用 · 推送工作流并触发云端构建
# 用法：在 VidlandApp 目录执行  .\push-and-build.ps1
# 需要带 repo + workflow 权限的 GitHub Personal Access Token

$ErrorActionPreference = "Stop"
$Repo = "NeilYuchengCai/vidland-ipad"
$Branch = "main"
$Workflow = "build-ipa.yml"
$Proxy = "http://192.168.3.64:7890"

Write-Host "维兰德 iPad 应用 · 云端构建" -ForegroundColor Cyan
$token = Read-Host "请粘贴带 repo + workflow 权限的 GitHub Token" -AsSecureString
$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($token))

$headers = @{
    "Authorization" = "Bearer $plain"
    "Accept" = "application/vnd.github+json"
    "X-GitHub-Api-Version" = "2022-11-28"
}
if ($Proxy) {
    $env:HTTPS_PROXY = $Proxy
    $env:HTTP_PROXY = $Proxy
}

function Api($method, $path, $body) {
    $uri = "https://api.github.com/repos/$Repo$path"
    $params = @{ Method = $method; Uri = $uri; Headers = $headers }
    if ($body) {
        $params.Body = ($body | ConvertTo-Json -Compress -Depth 10)
        $params.ContentType = "application/json"
    }
    return Invoke-RestMethod @params
}

Write-Host "`n[1/4] 推送工作流文件..." -ForegroundColor Yellow
$wfPath = ".github/workflows/build-ipa.yml"
if (-not (Test-Path $wfPath)) { throw "找不到 $wfPath" }
$content = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path $wfPath)))
try {
    $existing = Api GET "/contents/$wfPath"
    $sha = $existing.sha
    Api PUT "/contents/$wfPath" @{ message="更新 IPA 云构建工作流"; content=$content; sha=$sha } | Out-Null
} catch {
    Api PUT "/contents/$wfPath" @{ message="添加 IPA 云构建工作流"; content=$content } | Out-Null
}
Write-Host "  工作流已上传" -ForegroundColor Green

Write-Host "`n[2/4] 触发构建..." -ForegroundColor Yellow
Api POST "/actions/workflows/$Workflow/dispatches" @{ ref=$Branch } | Out-Null
Write-Host "  已触发，等待云主机编译（通常 3-8 分钟）" -ForegroundColor Green

Write-Host "`n[3/4] 等待构建完成..." -ForegroundColor Yellow
$run = $null
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 20
    $runs = Api GET "/actions/runs?per_page=5"
    $run = $runs.workflow_runs | Where-Object { $_.name -like "*构建*" } | Select-Object -First 1
    if (-not $run) { Write-Host "  尚未看到运行记录，继续等待..."; continue }
    Write-Host "  状态: $($run.status) / $($run.conclusion)"
    if ($run.status -eq "completed") { break }
}
if (-not $run -or $run.status -ne "completed") {
    throw "构建未在 20 分钟内完成，请到 Actions 页面查看"
}
if ($run.conclusion -ne "success") {
    throw "构建失败（$($run.conclusion)）。打开 $($run.html_url) 查看日志"
}
Write-Host "  构建成功" -ForegroundColor Green

Write-Host "`n[4/4] 下载 IPA..." -ForegroundColor Yellow
$artifacts = Api GET "/actions/runs/$($run.id)/artifacts"
$artifact = $artifacts.artifacts | Where-Object { $_.name -like "*IPA*" } | Select-Object -First 1
if (-not $artifact) { throw "未找到 IPA Artifact" }
$zip = Join-Path (Get-Location) "build\VidlandApp-unsigned.ipa.zip"
New-Item -ItemType Directory -Force -Path (Split-Path $zip) | Out-Null
Invoke-WebRequest -Uri $artifact.archive_download_url -Headers $headers -OutFile $zip
$dest = Join-Path (Get-Location) "build\ipa"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Expand-Archive -Path $zip -DestinationPath $dest -Force
Get-ChildItem $dest | ForEach-Object { Write-Host "  $($_.FullName)" -ForegroundColor Cyan }

Write-Host "`n完成。请把 build\ipa\VidlandApp-unsigned.ipa 用 Sideloadly 签名安装。" -ForegroundColor Green
Write-Host "若编译报错，把 $($run.html_url) 的日志发回给我。" -ForegroundColor Yellow
