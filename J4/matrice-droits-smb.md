# Matrice des droits — partages Sonagri

Serveur : `SRV-WIN-COTONOU` (192.168.10.10) — domaine `sonagri.local`
Script d'application : `New-SonagriShares.ps1`

## Principe

| Couche | Règle appliquée |
|---|---|
| Partage (SMB) | `Tout le monde` : Contrôle total, sur tous les partages |
| NTFS | Droits fins par groupe ; c'est cette couche qui filtre réellement |
| Droit effectif | Le plus restrictif des deux, donc le droit NTFS |
| Héritage | Rompu sur `C:\Partages` et sur chaque dossier partagé, pour ne pas hériter des droits du disque `C:\` (où `Utilisateurs` peut lire) |
| Administration | `SYSTEM` et `BUILTIN\Administrateurs` : Contrôle total sur chaque dossier |
| Visibilité | Partages masqués (`$`) et énumération basée sur l'accès (`AccessBased`) |

## Matrice

| Partage | Chemin | Groupe | Droit NTFS | Partage SMB | Testé le | Résultat |
|---|---|---|---|---|---|---|
| `Public$` | `C:\Partages\Public` | Utilisateurs du domaine | Lecture | Contrôle total | | |
| `Compta$` | `C:\Partages\Compta` | GS_Comptabilite | Modifier | Contrôle total | 2026-12-17 18h00 | `m.ahouandjinou` (GS_Comptabilite) : dépôt et lecture de `registre-test.txt` réussis |
| `Qualite$` | `C:\Partages\Qualite` | GS_Qualite | Modifier | Contrôle total | 2026-12-17 | `c.akpovi` (GS_Qualite) : dépôt et lecture de `registre-test.txt` réussis |
| `Qualite$` | `C:\Partages\Qualite` | *(hors groupe)* | aucun | Contrôle total | 2026-12-17 | `m.ahouandjinou` (GS_Comptabilite) : `NT_STATUS_ACCESS_DENIED` en lecture et en écriture |
| `Direction$` | `C:\Partages\Direction` | GS_Direction | Modifier | Contrôle total | | |
| `Scripts$` | `C:\Partages\Scripts` | GS_Informatique | Modifier | Contrôle total | | |
| `Scripts$` | `C:\Partages\Scripts` | Utilisateurs du domaine | Lecture | Contrôle total | | |

## Méthode de test

Client : VM `srv-ubuntu-cotonou` (192.168.10.20), accès réseau par `smbclient`.
Comptes de test : `c.akpovi` et `m.ahouandjinou`, mot de passe fixé et changement à la première connexion désactivé pour les besoins du test.

```bash
# Autorisation
smbclient '//srv-win-cotonou.sonagri.local/Qualite$' -U 'SONAGRI\c.akpovi' -c 'put registre-test.txt; ls'
# Refus
smbclient '//srv-win-cotonou.sonagri.local/Qualite$' -U 'SONAGRI\m.ahouandjinou' -c 'ls; put registre-test.txt'
```

Lecture du refus : l'authentification de `m.ahouandjinou` réussit et le partage la laisse entrer
(`Tout le monde` : Contrôle total). C'est NTFS qui bloque la lecture comme l'écriture, faute
d'appartenance à `GS_Qualite`.
