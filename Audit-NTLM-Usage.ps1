<#
   Script: Audit-NTLM-Usage.ps1
   Purpose: Enable NTLM audit logging; collect recent NTLM authentication events; export details for review.
#>

# --- CONFIG ---
# Output file path
$outputCsv = "$env:USERPROFILE\Desktop\NTLM_Usage_Report.csv"

# Lookback period (in days)
$lookbackDays = 7

# --- Step 1: Enable NTLM auditing (incoming) ---
$regPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa"
try {
    Set-ItemProperty -Path $regPath -Name "AuditReceivingNTLMTraffic" -Value 1 -Force
    Write-Host "NTLM auditing enabled (AuditReceivingNTLMTraffic = 1)" -ForegroundColor Green
} catch {
    Write-Warning "Failed to set audit policy. You might not have admin privileges."
}

Write-Host "You may need to wait a few minutes for events to be logged." -ForegroundColor Yellow

# --- Step 2: Fetch NTLM events from Event Log ---
$logName = "Microsoft-Windows-NTLM/Operational"
$since   = (Get-Date).AddDays(-$lookbackDays)

$events = Get-WinEvent -LogName $logName -ErrorAction SilentlyContinue |
          Where-Object { $_.TimeCreated -ge $since }

if (-not $events) {
    Write-Host "No NTLM events found in the last $lookbackDays days." -ForegroundColor Yellow
    exit 0
}

# --- Step 3: Extract useful data from events ---
$records = foreach ($evt in $events) {
    $msg = $evt.Message

    # Basic parse — NTLM logs tend to have named fields
    # We'll try to extract relevant lines
    $data = @{
        TimeGenerated = $evt.TimeCreated
        EventID       = $evt.Id
    }

    # Helper function to extract value from message by key
    function Get-Field($key) {
      if ($msg -match "(?m)^\s*$key\s*:\s*(.+)$") {
        return ($matches[1].Trim())
      } else {
        return $null
      }
    }

    $data.UserName          = Get-Field "Username"
    $data.ClientMachine     = Get-Field "Client Machine"
    $data.ClientIP          = Get-Field "Client IP"
    $data.ProcessName       = Get-Field "Process Name"
    $data.ProcessPID        = Get-Field "Process PID"
    $data.NTLMVersion       = Get-Field "NTLM Version"
    $data.SessionKeyStatus  = Get-Field "Session Key Status"
    $data.ChannelBinding    = Get-Field "Channel Binding"
    $data.StatusMessage     = Get-Field "Status Message"

    New-Object psobject -Property $data
}

# --- Step 4: Export to CSV ---
$records | Export-Csv -Path $outputCsv -NoTypeInformation -Encoding UTF8
Write-Host "Exported $($records.Count) NTLM events to $outputCsv" -ForegroundColor Green
