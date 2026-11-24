# archive — mce_klusterlet_fix

## Statut : archivé (non déployé)

Ce rôle a été développé et testé en octobre 2026, puis retiré du playbook principal
car **TechZone propose une option native** pour désactiver l'import automatique du cluster
dans le hub ACM supérieur (hub01), ce qui rend la fix Ansible inutile dans le cas normal.

Le rôle reste archivé ici au cas où cette option TechZone ne serait pas disponible
sur certains clusters ou certaines versions.

---

## Problème résolu

Lorsqu'un cluster TechZone est importé dans un hub ACM supérieur (hub01), l'import
**écrase le klusterlet** créé par le MCE local pour `local-cluster`. Il n'existe
qu'un seul klusterlet par cluster. Résultat :

- `local-cluster` passe en `Available=Unknown / ManagedClusterLeaseUpdateStopped`
- `hypershift-addon` devient `Unknown` → la console MCE refuse de créer des clusters HCP
- Le MCE lui-même passe en `Progressing` (conséquence, pas cause)

## Ce que fait le rôle

1. **Guard** : ne s'exécute que si MCE est installé ET `ocp_api_url` contient `techzone.ibm.com`
2. **Détecte** le conflit : `klusterlet.spec.clusterName != "local-cluster"`
3. **Si conflit** :
   - Supprime le klusterlet hijacké par hub01, attend la disparition complète du namespace
   - Réapplique `crds.yaml` + `import.yaml` depuis le secret `local-cluster-import`
4. **Pose deux VAPs** (après reimport) pour bloquer hub01 :
   - `block-hub-klusterlet-hijack` : bloque tout klusterlet avec `clusterName != local-cluster`
   - `block-hub-bootstrap-secret-overwrite` : bloque l'écrasement du secret `bootstrap-hub-kubeconfig`
5. **Vérifie** `local-cluster Available=True` et `hypershift-addon Available=True`

## Bugs rencontrés et corrigés pendant les tests

| Bug | Fix |
|---|---|
| Guard MCE refusait `Progressing` | Accepter `Available` ou `Progressing` |
| Cleanup AMW supprimait le CRD klusterlets (ownerReference) | **Suppression du cleanup AMW** — le klusterlet les évicte naturellement |
| Wait après delete portait sur les Pods, namespace restait `Terminating` → 404 sur reimport | Attendre la disparition du **Namespace** lui-même |
| `decodeBase64()` / `parseYAML()` inexistants en CEL OCP | VAP bootstrap-secret : `expression: "false"` + exemptions par `matchConditions` |
| Timeout `hypershift-addon` trop court (5 min) | Timeout dédié : 40 min / poll 30s |

## Utilisation manuelle (si besoin)

```bash
# Ajouter le rôle dans site.yml et définir deploy_mce_klusterlet_fix: true
# OU lancer directement :
ansible-playbook site.yml \
  -e ocp_api_url=https://api.<cluster>.techzone.ibm.com:6443 \
  -e ocp_username=kubeadmin \
  -e ocp_password=<password> \
  -e ocp_validate_certs=false \
  --tags mce_klusterlet_fix
```

## Suppression des VAPs après fix (pour redonner le contrôle à hub01)

```bash
oc delete validatingadmissionpolicy \
  block-hub-klusterlet-hijack \
  block-hub-bootstrap-secret-overwrite
oc delete validatingadmissionpolicybinding \
  block-hub-klusterlet-hijack-binding \
  block-hub-bootstrap-secret-overwrite-binding
```
