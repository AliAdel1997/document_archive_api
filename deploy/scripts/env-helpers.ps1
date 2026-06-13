function Get-EnvFileValues {
  param(
    [Parameter(Mandatory = $true)]
    [string]$EnvPath
  )

  $values = @{}

  if (-not (Test-Path $EnvPath)) {
    throw "Env file not found: $EnvPath"
  }

  foreach ($rawLine in Get-Content $EnvPath) {
    $line = $rawLine.Trim()
    if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith('#')) {
      continue
    }

    $separatorIndex = $line.IndexOf('=')
    if ($separatorIndex -lt 1) {
      continue
    }

    $key = $line.Substring(0, $separatorIndex).Trim()
    $value = $line.Substring($separatorIndex + 1).Trim()

    if ($value.Length -ge 2) {
      if (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))) {
        $value = $value.Substring(1, $value.Length - 2)
      }
    }

    $values[$key] = $value
  }

  return $values
}

function Get-DatabaseUrlParts {
  param(
    [Parameter(Mandatory = $true)]
    [string]$DatabaseUrl
  )

  $uri = [System.Uri]$DatabaseUrl
  $userInfoParts = $uri.UserInfo.Split(':', 2)
  $databaseName = $uri.AbsolutePath.TrimStart('/')

  return @{
    Host = $uri.Host
    Port = if ($uri.Port -gt 0) { $uri.Port.ToString() } else { '5432' }
    Username = [System.Uri]::UnescapeDataString($userInfoParts[0])
    Password = if ($userInfoParts.Length -gt 1) { [System.Uri]::UnescapeDataString($userInfoParts[1]) } else { '' }
    DatabaseName = $databaseName
  }
}
