#!/bin/bash
# Génère les commandes targetcli ACL pour tous les workers et infra nodes

TARGET_ACL="/iscsi/iqn.2022-06.com.scale.scalenode1:tgt0/tpg1/acls"

echo "TARGET_ACL=\"${TARGET_ACL}\""
echo ""

for NODE in $(oc get nodes -l 'node-role.kubernetes.io/worker' -o name | sed 's|node/||'); do
  IQN=$(oc debug node/${NODE} -- chroot /host cat /etc/iscsi/initiatorname.iscsi 2>/dev/null | grep InitiatorName | cut -d= -f2)
  [[ -n "$IQN" ]] && echo "sudo targetcli \${TARGET_ACL} create ${IQN}"
done

echo ""
echo "sudo targetcli / saveconfig"
