<#
.SYNOPSIS
    Sprint 03 - J4 : cree les partages Sonagri et applique les droits NTFS selon la matrice.
.DESCRIPTION
    Regle appliquee : partage large (Tout le monde : Controle total), NTFS fin par groupe.
    - C:\Partages est nettoye : seuls SYSTEM et Administrateurs y ont acces.
    - Chaque dossier partage a son heritage rompu et recoit ses droits explicites :
      SYSTEM + Administrateurs (Controle total) + le(s) groupe(s) de la matrice.
    Idempotent : les ACL sont reecrites a l'identique, les partages existants sont ignores.
.EXAMPLE
    .\New-SonagriShares.ps1
#>
[CmdletBinding()]
param()

Import-Module ActiveDirectory -ErrorAction Stop

#--- Comptes connus, resolus par leur SID (fonctionne en FR comme en EN) ---
function Get-NomDepuisSid([string]$Sid) {
    (New-Object System.Security.Principal.SecurityIdentifier $Sid).Translate(
        [System.Security.Principal.NTAccount]).Value
}
$DomSid         = (Get-ADDomain).DomainSID.Value
$Systeme        = Get-NomDepuisSid "S-1-5-18"          # AUTORITE NT\Systeme
$Admins         = Get-NomDepuisSid "S-1-5-32-544"      # BUILTIN\Administrateurs
$ToutLeMonde    = Get-NomDepuisSid "S-1-1-0"           # Tout le monde
$UtilisateursDom = Get-NomDepuisSid "$DomSid-513"      # SONAGRI\Utilisateurs du domaine

$Racine = "C:\Partages"

#--- Matrice des droits (boite a outils, page 8) --------------------------
$Matrice = @(
    @{ Partage = "Public$";    Dossier = "Public";    Desc = "Documents publics Sonagri"
       Droits  = @(@{ Qui = $UtilisateursDom;         Droit = "ReadAndExecute" }) }
    @{ Partage = "Compta$";    Dossier = "Compta";    Desc = "Comptabilite"
       Droits  = @(@{ Qui = "SONAGRI\GS_Comptabilite"; Droit = "Modify" }) }
    @{ Partage = "Qualite$";   Dossier = "Qualite";   Desc = "Registres de controle qualite"
       Droits  = @(@{ Qui = "SONAGRI\GS_Qualite";      Droit = "Modify" }) }
    @{ Partage = "Direction$"; Dossier = "Direction"; Desc = "Direction"
       Droits  = @(@{ Qui = "SONAGRI\GS_Direction";    Droit = "Modify" }) }
    @{ Partage = "Scripts$";   Dossier = "Scripts";   Desc = "Scripts d'administration"
       Droits  = @(@{ Qui = "SONAGRI\GS_Informatique"; Droit = "Modify" },
                   @{ Qui = $UtilisateursDom;          Droit = "ReadAndExecute" }) }
)

#--- Fonctions --------------------------------------------------------------
function New-Regle([string]$Qui, [string]$Droit) {
    New-Object System.Security.AccessControl.FileSystemAccessRule(
        $Qui, $Droit, "ContainerInherit,ObjectInherit", "None", "Allow")
}

function Set-AclStricte([string]$Chemin, $Regles) {
    $Acl = Get-Acl $Chemin
    $Acl.SetAccessRuleProtection($true, $false)              # rompre l'heritage, sans copie
    @($Acl.Access) | ForEach-Object { [void]$Acl.RemoveAccessRule($_) }   # repartir de zero
    $Acl.AddAccessRule((New-Regle $Systeme "FullControl"))
    $Acl.AddAccessRule((New-Regle $Admins  "FullControl"))
    foreach ($R in $Regles) { $Acl.AddAccessRule((New-Regle $R.Qui $R.Droit)) }
    Set-Acl -Path $Chemin -AclObject $Acl
}

#--- 1. Dossier racine, reserve aux administrateurs -------------------------
New-Item -Path $Racine -ItemType Directory -Force | Out-Null
Set-AclStricte -Chemin $Racine -Regles @()
Write-Host "OK    NTFS   $Racine : SYSTEM + Administrateurs uniquement" -ForegroundColor Green

#--- 2. Dossiers, droits NTFS, partages -------------------------------------
foreach ($P in $Matrice) {
    $Chemin = Join-Path $Racine $P.Dossier
    New-Item -Path $Chemin -ItemType Directory -Force | Out-Null

    Set-AclStricte -Chemin $Chemin -Regles $P.Droits
    $Resume = ($P.Droits | ForEach-Object { "$($_.Qui)=$($_.Droit)" }) -join ", "
    Write-Host "OK    NTFS   $Chemin : $Resume" -ForegroundColor Green

    if (Get-SmbShare -Name $P.Partage -ErrorAction SilentlyContinue) {
        Write-Host "SKIP  SMB    $($P.Partage) existe deja" -ForegroundColor Yellow
    } else {
        New-SmbShare -Name $P.Partage -Path $Chemin -FullAccess $ToutLeMonde `
                     -FolderEnumerationMode AccessBased -Description $P.Desc | Out-Null
        Write-Host "OK    SMB    $($P.Partage) -> $Chemin (Tout le monde : Controle total)" -ForegroundColor Green
    }
}

#--- Preuve -----------------------------------------------------------------
Write-Host "`n--- Partages ---" -ForegroundColor Cyan
Get-SmbShare | Where-Object Path -like "$Racine\*" | Format-Table Name, Path, Description -AutoSize

Write-Host "--- Droits NTFS sur Qualite ---" -ForegroundColor Cyan
(Get-Acl "$Racine\Qualite").Access |
    Format-Table IdentityReference, FileSystemRights, IsInherited -AutoSize
