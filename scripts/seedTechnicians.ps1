$ErrorActionPreference = 'Stop'
if ((git branch --show-current) -ne 'develop') {
    throw 'Run this script on develop.'
}

$cli = Get-Command sf -ErrorAction SilentlyContinue
if ($cli) {
    $sf = $cli.Source
} else {
    $sf = Join-Path $env:APPDATA 'npm/sf.cmd'
    $env:Path = 'C:/Program Files/nodejs;' + $env:Path
}

$org = & $sf data query --query 'SELECT OrganizationType, IsSandbox FROM Organization' --target-org AssetCareDev --json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or $org.result.records[0].OrganizationType -ne 'Developer Edition' -or $org.result.records[0].IsSandbox) {
    throw 'Verify the AssetCareDev Developer Edition connection.'
}

$technicians = @(
    @{ Code = 'TECH-001'; Name = 'Arjun Patel'; Specialty = 'Air Compressors'; Available = $true; Capacity = 3 }
    @{ Code = 'TECH-002'; Name = 'Neha Shah'; Specialty = 'Air Compressors'; Available = $true; Capacity = 2 }
    @{ Code = 'TECH-003'; Name = 'Ravi Desai'; Specialty = 'Industrial Pumps'; Available = $true; Capacity = 3 }
    @{ Code = 'TECH-004'; Name = 'Priya Joshi'; Specialty = 'Power Generators'; Available = $true; Capacity = 2 }
    @{ Code = 'TECH-005'; Name = 'Karan Mehta'; Specialty = 'Industrial Pumps'; Available = $false; Capacity = 2 }
)
$records = foreach ($technician in $technicians) {
    @{
        attributes = @{ type = 'Technician__c' }
        Technician_Code__c = $technician.Code
        Name = $technician.Name
        Specialization__c = $technician.Specialty
        Active__c = $true
        Available__c = $technician.Available
        Max_Concurrent_Cases__c = $technician.Capacity
    }
}
$body = @{ allOrNone = $true; records = $records } | ConvertTo-Json -Depth 5
$file = [IO.Path]::GetTempFileName()
try {
    [IO.File]::WriteAllText($file, $body)
    $response = & $sf api request rest /services/data/v68.0/composite/sobjects/Technician__c/Technician_Code__c --method PATCH --body "@$file" --target-org AssetCareDev --json | ConvertFrom-Json
    $results = $response.result.body
    if ($LASTEXITCODE -ne 0 -or $results.Count -ne $records.Count -or ($results | Where-Object { !$_.success })) {
        throw 'Technician upsert failed. Check access, specialization values and capacity.'
    }
    $created = @($results | Where-Object created).Count
    Write-Output "Technicians created $created, updated $($results.Count - $created)."
} finally {
    Remove-Item -LiteralPath $file
}
