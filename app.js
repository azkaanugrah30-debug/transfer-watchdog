// Transfer Watchdog — frontend logic (static, no build step, no API key).
// Reads AlertBoard on Lasna testnet straight from the public RPC.

var CONFIG = {
  rpc: "https://lasna-rpc.rnk.dev/",
  explorer: "https://lasna.reactscan.net",
  // Filled in after deploy:
  ping: "",
  reactive: "",
  board: "",
  deployBlock: 0,
  // Proof of the first full loop (origin -> reactive -> callback), filled after the live test:
  proof: { origin: "", reactive: "", callback: "" }
};

var GET_ALERTS_SELECTOR = "0xff63ca34";
var PING_SELECTOR = "0x773acdef"; // ping(uint256)

function $(id) { return document.getElementById(id); }

function rpc(method, params) {
  return fetch(CONFIG.rpc, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: method, params: params })
  }).then(function (r) { return r.json(); }).then(function (j) {
    if (j.error) throw new Error(j.error.message || "RPC error");
    return j.result;
  });
}

function word(hex, i) {
  return hex.slice(2 + i * 64, 2 + (i + 1) * 64);
}

function decodeAlerts(hex) {
  if (!hex || hex === "0x") return [];
  var len = parseInt(word(hex, 1), 16);
  var out = [];
  for (var n = 0; n < len; n++) {
    var base = 2 + n * 5;
    out.push({
      kind: parseInt(word(hex, base), 16),
      from: "0x" + word(hex, base + 1).slice(24),
      to: "0x" + word(hex, base + 2).slice(24),
      value: BigInt("0x" + word(hex, base + 3)),
      timestamp: parseInt(word(hex, base + 4), 16)
    });
  }
  return out;
}

function shortAddr(a) {
  if (!a) return "—";
  return a.slice(0, 6) + "…" + a.slice(-4);
}

function fmtValue(a) {
  if (a.kind === 1) {
    // WETH, 18 decimals
    var whole = a.value / 1000000000000000000n;
    var frac = a.value % 1000000000000000000n;
    var fracStr = frac.toString().padStart(18, "0").slice(0, 4);
    return whole.toString() + "." + fracStr + " WETH";
  }
  return a.value.toString() + " (ping)";
}

function fmtTime(ts) {
  if (!ts) return "—";
  return new Date(ts * 1000).toLocaleString();
}

function explorerLink(kind, hash, label) {
  var a = document.createElement("a");
  a.href = CONFIG.explorer + "/" + kind + "/" + hash;
  a.target = "_blank";
  a.rel = "noopener";
  a.textContent = label || hash;
  a.className = "mono";
  return a;
}

function fillContracts() {
  var map = { "addr-ping": CONFIG.ping, "addr-reactive": CONFIG.reactive, "addr-board": CONFIG.board };
  Object.keys(map).forEach(function (id) {
    var el = $(id);
    el.textContent = "";
    if (map[id]) el.appendChild(explorerLink("address", map[id], map[id]));
    else el.textContent = "not deployed yet";
  });
  $("ping-cmd").textContent = CONFIG.ping
    ? "cast send " + CONFIG.ping + ' "ping(uint256)" 250 \\\n  --rpc-url https://lasna-rpc.rnk.dev/ --private-key $KEY'
    : "cast send <PING_ADDRESS> \"ping(uint256)\" 250 \\\n  --rpc-url https://lasna-rpc.rnk.dev/ --private-key $KEY";
  var proof = CONFIG.proof;
  [["proof-origin", proof.origin], ["proof-reactive", proof.reactive], ["proof-callback", proof.callback]].forEach(function (pair) {
    var el = $(pair[0]);
    el.textContent = "";
    if (pair[1]) el.appendChild(explorerLink("tx", pair[1], pair[1]));
    else el.textContent = "—";
  });
}

function loadAlerts() {
  if (!CONFIG.board) {
    $("alerts-loading").textContent = "Contracts are not deployed yet — check back after the deploy.";
    $("alerts-note").textContent = "";
    return Promise.resolve();
  }
  $("alerts-loading").textContent = "Loading alerts from Lasna…";
  return rpc("eth_call", [{ to: CONFIG.board, data: GET_ALERTS_SELECTOR }, "latest"])
    .then(function (hex) {
      var alerts = decodeAlerts(hex);
      $("stat-alerts").textContent = alerts.length;
      if (alerts.length) {
        var last = alerts[alerts.length - 1];
        $("stat-last").textContent = fmtValue(last);
      } else {
        $("stat-last").textContent = "—";
      }
      var body = $("alerts-body");
      body.textContent = "";
      if (!alerts.length) {
        $("alerts-loading").textContent = "No alerts yet. Send a test ping below to fire the first one.";
        $("alerts-table").style.display = "none";
      } else {
        $("alerts-loading").style.display = "none";
        $("alerts-table").style.display = "";
        alerts.slice().reverse().forEach(function (a) {
          var tr = document.createElement("tr");
          var tdKind = document.createElement("td");
          var tag = document.createElement("span");
          tag.className = "tag " + (a.kind === 1 ? "transfer" : "ping");
          tag.textContent = a.kind === 1 ? "TRANSFER" : "PING";
          tdKind.appendChild(tag);
          var tdAddr = document.createElement("td");
          tdAddr.className = "mono";
          tdAddr.textContent = shortAddr(a.from) + " → " + (a.kind === 1 ? shortAddr(a.to) : "—");
          var tdVal = document.createElement("td");
          tdVal.textContent = fmtValue(a);
          var tdTime = document.createElement("td");
          tdTime.textContent = fmtTime(a.timestamp);
          tr.appendChild(tdKind); tr.appendChild(tdAddr); tr.appendChild(tdVal); tr.appendChild(tdTime);
          body.appendChild(tr);
        });
      }
      $("alerts-note").textContent = "Read live from AlertBoard on Lasna.";
    })
    .catch(function (e) {
      $("alerts-loading").textContent = "Could not load alerts: " + e.message + " (Lasna RPC may be busy — try Refresh).";
    });
}

function sendPing() {
  var status = $("ping-status");
  if (!CONFIG.ping) { status.textContent = "Contracts are not deployed yet."; return; }
  if (!window.ethereum) {
    status.textContent = "No wallet detected in this browser — use the cast command below instead.";
    return;
  }
  var btn = $("ping-btn");
  btn.disabled = true;
  status.textContent = "Requesting wallet…";
  var valueHex = (250).toString(16).padStart(64, "0");
  window.ethereum.request({ method: "eth_requestAccounts" })
    .then(function (accounts) {
      return window.ethereum.request({
        method: "eth_sendTransaction",
        params: [{ from: accounts[0], to: CONFIG.ping, data: PING_SELECTOR + valueHex }]
      });
    })
    .then(function (txHash) {
      status.textContent = "Ping sent: " + txHash + " — the alert should appear within a minute. Refreshing…";
      setTimeout(loadAlerts, 30000);
      setTimeout(loadAlerts, 60000);
    })
    .catch(function (e) {
      status.textContent = "Ping failed: " + (e && e.message ? e.message : e);
    })
    .finally(function () { btn.disabled = false; });
}

$("refresh-btn").addEventListener("click", loadAlerts);
$("ping-btn").addEventListener("click", sendPing);
fillContracts();
loadAlerts();
