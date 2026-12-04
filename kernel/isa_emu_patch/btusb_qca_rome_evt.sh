#!/bin/sh
# QCA6174 ROME (e.g. 0cf3:e300 on Galaxy Book 12) truncates unsupported AOSP vendor
# opcode 0xfd57 in HCI Command Complete to 0x0157, causing Android's desktop BT HAL
# to panic with UnexpectedPacket and synthesize Hardware Error 0x35.
set -e
F=${1:-/build/src/drivers/bluetooth/btusb.c}
[ -f "$F" ] || { echo "missing $F" >&2; exit 1; }
grep -q 'btusb_recv_evt_qca_rome' "$F" && { echo "btusb_qca_rome_evt: already applied"; exit 0; }
python3 - "$F" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
fn_anchor = "static int btusb_recv_evt_qca(struct hci_dev *hdev, struct sk_buff *skb)"
fn_add = """static int btusb_recv_evt_qca_rome(struct hci_dev *hdev, struct sk_buff *skb)
{
\tif (skb->len >= 6 &&
\t    skb->data[0] == HCI_EV_CMD_COMPLETE &&
\t    skb->data[3] == 0x57 && skb->data[4] == 0x01)
\t\tskb->data[4] = 0xfd;
\treturn hci_recv_frame(hdev, skb);
}

"""
assert fn_anchor in s, "missing btusb_recv_evt_qca"
s = s.replace(fn_anchor, fn_add + fn_anchor, 1)

probe_anchor = "\tif (id->driver_info & BTUSB_QCA_ROME) {\n\t\tdata->setup_on_usb = btusb_setup_qca;"
probe_repl = "\tif (id->driver_info & BTUSB_QCA_ROME) {\n\t\tdata->recv_event = btusb_recv_evt_qca_rome;\n\t\tdata->setup_on_usb = btusb_setup_qca;"
assert probe_anchor in s, "missing BTUSB_QCA_ROME probe block"
s = s.replace(probe_anchor, probe_repl, 1)
open(p, "w").write(s)
print("btusb_qca_rome_evt: applied")
PY
