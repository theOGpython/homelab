# 🤖 Open WebUI + Ollama on the Mac mini: private AI chat

| | |
|---|---|
| Chat | `https://ai.tailc33d1b.ts.net` · LAN `http://192.168.3.201:3060` |
| Models | Ollama on the **Mac mini** (M4, 16 GB) at `192.168.3.52:11434` |
| Data | `/opt/stacks/open-webui` (chats, users, settings) |

The OptiPlex has no GPU, so the models run on the Mac mini; this stack is just the web app.

## Mac mini (once)
1. Install Ollama (ollama.com or `brew install --cask ollama`), open it.
2. Settings → **Expose Ollama to the network** on. (Older versions: `launchctl setenv OLLAMA_HOST "0.0.0.0:11434"`, restart Ollama.)
3. Models (16 GB: stay at ~9B and below):
   ```bash
   ollama pull qwen3.5:9b          # everyday chat, writing, Home Assistant
   ollama pull nomic-embed-text    # document search in Open WebUI
   ```
4. System Settings → Energy: **Prevent automatic sleeping when the display is off**, **Start up automatically
   after a power failure**. General → Login Items: add **Ollama**.
5. Router (AX3S): DHCP reservation so the Mac keeps `192.168.3.52`.

Ollama has no password: never forward port 11434 on the router (LAN + tailnet only).

## Deploy
```bash
cd /opt/homelab/docker/open-webui && bash setup-env.sh && docker compose up -d
```
Disable key expiry for the **ai** machine in Tailscale. The first account you create is the **admin**;
anyone else who signs up waits until you approve them (Admin panel → Users).

## Also using the Mac mini
- **Home Assistant:** Settings → Devices & services → Add **Ollama** → URL `http://192.168.3.52:11434`,
  model `qwen3.5:9b`, allow it to control the house (Assist). Then Settings → Voice assistants → set it as the
  conversation agent.
- **n8n:** "Ollama Chat Model" node, base URL `http://192.168.3.52:11434`.

## Notes
- First reply after a while is slower (the model loads into memory); then it's quick.
- If the Mac is asleep or off, chat shows "no models": wake it, refresh.
