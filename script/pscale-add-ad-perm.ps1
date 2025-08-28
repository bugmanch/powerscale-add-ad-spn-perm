<#
.SYNOPSIS
This Powershell script adds the "Write ServicePrincipalName" permission to a Powerscale cluster on its own Computer Object in Active Directory. This allows the Powerscale cluster to automatically
fix its SPNs when creating new Access Zones or modifying Network configuration.

.DESCRIPTION

Created by: 
Thomas Bettems
thomas.bettems@dell.com

Changelog:
1.0.0 - 2025-08-27 - T. Bettems
    - Initial Version

.PARAMETER PscaleClusterName
Powerscale Cluster Name. The name of the Computer Object that has been created in Active Directory

.PARAMETER GranteeName
If specified, the permissions will be assigned to this object instead. Useful for Superna: the DR cluster must have the permissions to edit SPNs from the Primary cluster.

.EXAMPLE
PS> pscale-add-perm.ps1 -PscaleClusterName "isilon-prd"

Add the Set ServicePrincipalName permission to Computer Object isilon-prd in Active Directory on itself

.EXAMPLE
PS> pscale-add-perm.ps1 -PscaleClusterName "isilon-prd" -GranteeName "isilon-dr"

Grants Computer Object isilon-dr the right to modify ServicePrincipalNames for object isilon-prd
#>

#Requires -Version 5.0
#Requires -Modules ActiveDirectory


[CmdletBinding()]
param (
    [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
    [ValidateNotNullorEmpty()]
    [string] $PscaleClusterName,
    [Parameter(Mandatory = $false)]
    [string] $GranteeName
)

# Get the Powerscale cluster computer object
try{
    $isiComputer = Get-ADComputer -Identity $PscaleClusterName
} catch {
    Write-Error "Error: the Powerscale cluster computer object cannot be found in Active Directory"
    Exit
}
# Get the Powerscale cluster DistinguishedName from Active Directory
$isiDn = $isiComputer.DistinguishedName

# Get the current ACL
$acl = Get-ACL -Path ("AD:\" + $isiDn)

if (!$GranteeName) {
    Write-Debug "Grantee name is not set. So I will apply the permission to myself"
    $granteeSID = New-Object System.Security.Principal.SecurityIdentifier $isiComputer.SID
} else {
    Write-Debug "Grantee name is set. I'll grant the permission to it"
    $GranteeADObject = Get-ADComputer -Identity $GranteeName
    $granteeSID = New-Object System.Security.Principal.SecurityIdentifier $GranteeADObject.SID
}

# Define the new access rule
$identity = New-Object System.Security.Principal.SecurityIdentifier $granteeSID
$adRights = [System.DirectoryServices.ActiveDirectoryRights]::ReadProperty -bor `
            [System.DirectoryServices.ActiveDirectoryRights]::WriteProperty
$type = [System.Security.AccessControl.AccessControlType]::Allow
$inheritance = [System.DirectoryServices.ActiveDirectorySecurityInheritance]::All
# The servicePrincipalName has the below GUID in Active Directory
$objectType = New-Object guid "f3a64788-5306-11d1-a9c5-0000f80367c1"

Write-Debug ("Identity: " + $identity.Value)

$rule = New-Object System.DirectoryServices.ActiveDirectoryAccessRule($identity, $adRights, $type, $objectType, $inheritance)

# Add the rule
$acl.AddAccessRule($rule)

# Apply the new ACL
Set-ACL -Path ("AD:\" + $isiDn) -AclObject $acl