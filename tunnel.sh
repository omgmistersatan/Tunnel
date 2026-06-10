#!/bin/bash

# Colors and Styling
RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
PURPLE='\033[0;35m'
NC='\033[0m'

VPS_IP="152.55.176.244"
VPS_PORT="7000"
FRP_VERSION="0.60.0"
FRP_DIR="/usr/local/frp"

draw_header() {
    clear
    echo -e "${PURPLE}"
    echo "   ███████╗██████╗ ██╗ ██████╗    ████████╗███╗   ██╗"
    echo "   ██╔════╝██╔══██╗██║██╔════╝       ██║   ████╗  ██║"
    echo "   █████╗  ██████╔╝██║██║            ██║   ██╔██╗ ██║"
    echo "   ██╔══╝  ██╔══██╗██║██║            ██║   ██║╚██╗██║"
    echo "   ███████╗██║  ██║██║╚██████╗       ██║   ██║ ╚████║"
    echo "   ╚══════╝╚═╝  ╚═╝╚═╝ ╚═════╝      ╚═╝   ╚═╝  ╚═══╝"
    echo -e "${YELLOW}                 Creator: Eric TN | @EricTN${NC}"
    echo -e "${CYAN}  VPS: ${VPS_IP}${NC}"
    echo -e "${CYAN}======================================================${NC}"
}

progress_bar() {
    local task=$2
    local steps=20
    echo -ne "${YELLOW}[*] $task: [                    ] 0% \r"
    for ((i=1; i<=steps; i++)); do
        sleep 0.1
        percent=$((i * 5))
        bar=$(printf "%${i}s" | tr ' ' '#')
        space=$(printf "%$((steps-i))s")
        echo -ne "${YELLOW}[*] $task: [${GREEN}${bar}${NC}${space}] ${percent}% \r"
    done
    echo -e "\n${GREEN}    Done! ✅${NC}"
}

# 1. Install Dependencies
install_deps() {
    draw_header
    echo -e "${CYAN}🚀 Starting Installation...${NC}\n"

    sudo apt update -y > /dev/null 2>&1
    progress_bar 1 "System Update"

    sudo apt install -y curl npm wget > /dev/null 2>&1
    progress_bar 1 "Base Packages"

    sudo npm install -g pm2 > /dev/null 2>&1
    progress_bar 1 "PM2 Installation"

    # Instala frp
    echo -e "${YELLOW}[*] Downloading frp v${FRP_VERSION}...${NC}"
    wget -q "https://github.com/fatedier/frp/releases/download/v${FRP_VERSION}/frp_${FRP_VERSION}_linux_amd64.tar.gz" -O /tmp/frp.tar.gz
    sudo mkdir -p "$FRP_DIR"
    tar -xzf /tmp/frp.tar.gz -C /tmp/
    sudo cp "/tmp/frp_${FRP_VERSION}_linux_amd64/frpc" "$FRP_DIR/"
    sudo chmod +x "$FRP_DIR/frpc"
    rm -rf /tmp/frp.tar.gz "/tmp/frp_${FRP_VERSION}_linux_amd64"
    progress_bar 1 "frp Installation (TCP/UDP)"

    echo -e "\n${GREEN}✨ All dependencies installed successfully!${NC}"
    echo -e "${CYAN}ℹ️  frpc instalado em: ${FRP_DIR}/frpc${NC}"
    read -p "Press Enter to return to menu..."
}

select_protocol() {
    echo -e "${CYAN}🔌 Select Protocol:${NC}"
    echo -e "  ${YELLOW}[1]${NC} TCP"
    echo -e "  ${YELLOW}[2]${NC} UDP"
    read -p "Protocol [1-2]: " proto_choice
    case $proto_choice in
        1) PROTOCOL="tcp" ;;
        2) PROTOCOL="udp" ;;
        *) echo -e "${RED}Invalid, defaulting to TCP.${NC}"; PROTOCOL="tcp" ;;
    esac
}

# 2. Run Tunnel
run_tunnel() {
    draw_header
    echo -e "${CYAN}🛠️ Setup New Tunnel${NC}\n"

    read -p "🎯 Enter the local port to tunnel: " LOCAL_PORT
    if [[ -z "$LOCAL_PORT" || ! "$LOCAL_PORT" =~ ^[0-9]+$ ]]; then
        echo -e "${RED}Invalid port!${NC}"; sleep 1; return
    fi

    read -p "🌐 Enter the remote port to expose (Enter = same as local): " REMOTE_PORT
    if [[ -z "$REMOTE_PORT" || ! "$REMOTE_PORT" =~ ^[0-9]+$ ]]; then
        REMOTE_PORT=$LOCAL_PORT
    fi

    select_protocol

    TUNNEL_NAME="tunnel-${PROTOCOL}-${LOCAL_PORT}"
    CONFIG="/tmp/frpc-${TUNNEL_NAME}.toml"

    # Gera config frpc
    cat > "$CONFIG" << EOF
serverAddr = "${VPS_IP}"
serverPort = ${VPS_PORT}

[[proxies]]
name = "${TUNNEL_NAME}"
type = "${PROTOCOL}"
localIP = "127.0.0.1"
localPort = ${LOCAL_PORT}
remotePort = ${REMOTE_PORT}
EOF

    pm2 delete "$TUNNEL_NAME" > /dev/null 2>&1
    # ✅ Sintaxe correta para passar args ao frpc via PM2
    pm2 start "$FRP_DIR/frpc" --name "$TUNNEL_NAME" -- -c "$CONFIG"

    echo -e "\n${GREEN}🚀 Tunnel '${TUNNEL_NAME}' is running!${NC}"
    echo -e "${CYAN}🔗 Public Address: ${PURPLE}${VPS_IP}:${REMOTE_PORT}${NC} ${YELLOW}[${PROTOCOL^^}]${NC}"
    read -p "Press Enter to continue..."
}

# 3. Show Tunnels
show_tunnels() {
    draw_header
    echo -e "${CYAN}📊 Active Tunnels List${NC}"
    echo "----------------------------------------------------"

    TUNNELS=$(pm2 list | grep "tunnel-" | awk '{print $4}' | sort | uniq)

    if [ -z "$TUNNELS" ]; then
        echo -e "${RED}No active tunnels found.${NC}"
    else
        for T in $TUNNELS; do
            STATUS=$(pm2 jlist 2>/dev/null | grep -oP "(?<=\"name\":\"$T\").*?\"status\":\"\K[^\"]+" | head -n 1)

            if echo "$T" | grep -q "\-udp\-"; then
                PROTO_LABEL="${YELLOW}UDP${NC}"
            else
                PROTO_LABEL="${CYAN}TCP${NC}"
            fi

            # Extrai porta do nome
            PORT_NUM=$(echo "$T" | grep -oP '[0-9]+$')

            echo -e "${YELLOW}Name:${NC} $T | ${YELLOW}Status:${NC} ${GREEN}${STATUS}${NC} | ${YELLOW}Protocol:${NC} ${PROTO_LABEL}"
            echo -e "${GREEN}Address:${NC} ${PURPLE}${VPS_IP}:${PORT_NUM}${NC}"
            echo "----------------------------------------------------"
        done
    fi
    read -p "Press Enter to continue..."
}

# 4. Delete Tunnel
delete_tunnel() {
    draw_header
    echo -e "${RED}🗑️ Delete a Tunnel${NC}\n"

    select_protocol

    read -p "❌ Enter the local port of the tunnel to delete: " PORT
    TUNNEL_NAME="tunnel-${PROTOCOL}-${PORT}"

    pm2 delete "$TUNNEL_NAME" > /dev/null 2>&1
    rm -f "/tmp/frpc-${TUNNEL_NAME}.toml"

    echo -e "${GREEN}✅ Tunnel '${TUNNEL_NAME}' removed.${NC}"
    read -p "Press Enter to continue..."
}

# Main Loop
while true; do
    draw_header
    echo -e "${CYAN}  [1]${NC} 📥 Install Setup"
    echo -e "${CYAN}  [2]${NC} 🌐 Create New Tunnel (TCP/UDP)"
    echo -e "${CYAN}  [3]${NC} 📋 View Active Tunnels & IPs"
    echo -e "${CYAN}  [4]${NC} 🗑️  Delete Tunnel"
    echo -e "${RED}  [5] 🚪 Exit${NC}"
    echo ""
    read -p "Select options [1-5]: " choice

    case $choice in
        1) install_deps ;;
        2) run_tunnel ;;
        3) show_tunnels ;;
        4) delete_tunnel ;;
        5) echo "Goodbye!"; exit 0 ;;
        *) echo -e "${RED}Invalid selection!${NC}"; sleep 1 ;;
    esac
done
