#!/bin/bash

# Colors and Styling
RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
PURPLE='\033[0;35m'
NC='\033[0m'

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
    echo -e "${CYAN}======================================================${NC}"
}

progress_bar() {
    local duration=$1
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
    # ✅ socat adicionado para suporte a UDP
    sudo apt install -y curl npm socat > /dev/null 2>&1
    progress_bar 1 "Node.js + Socat Setup"
    sudo npm install -g pm2 > /dev/null 2>&1
    progress_bar 1 "PM2 Installation"
    curl -Ls https://github.com/ekzhang/bore/releases/download/v0.5.0/bore-v0.5.0-x86_64-unknown-linux-musl.tar.gz | tar -zxf -
    sudo mv bore /usr/local/bin/ > /dev/null 2>&1
    progress_bar 1 "Bore Tunnel Setup"
    echo -e "\n${GREEN}✨ All dependencies installed successfully!${NC}"
    read -p "Press Enter to return to menu..."
}

fetch_address() {
    local NAME=$1
    pm2 logs "$NAME" --lines 100 --nostream 2>/dev/null \
        | grep -oEi 'bore\.pub:[0-9]+' | tail -n 1 \
        | sed 's/bore.pub/161.35.110.36/I'
}

select_protocol() {
    echo -e "${CYAN}🔌 Select Protocol:${NC}"
    echo -e "  ${YELLOW}[1]${NC} TCP"
    echo -e "  ${YELLOW}[2]${NC} UDP  ${RED}(via socat bridge)${NC}"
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
    read -p "🎯 Enter the local port to tunnel: " PORT

    if [[ -z "$PORT" || ! "$PORT" =~ ^[0-9]+$ ]]; then
        echo -e "${RED}Invalid port!${NC}"; sleep 1; return
    fi

    select_protocol

    TUNNEL_NAME="tunnel-${PROTOCOL}-${PORT}"

    if [ "$PROTOCOL" = "udp" ]; then
        # ✅ bore só suporta TCP
        # socat faz bridge: UDP:PORT → TCP:PROXY_PORT → bore tunela PROXY_PORT
        PROXY_PORT=$((PORT + 20000))
        SOCAT_NAME="socat-${PORT}"
        SOCAT_SCRIPT="/tmp/socat-udp-${PORT}.sh"

        # Cria script do socat
        cat > "$SOCAT_SCRIPT" << EOF
#!/bin/bash
exec socat UDP4-LISTEN:${PORT},fork,reuseaddr TCP4:127.0.0.1:${PROXY_PORT}
EOF
        chmod +x "$SOCAT_SCRIPT"

        # Limpa instâncias antigas
        pm2 delete "$SOCAT_NAME"  > /dev/null 2>&1
        pm2 delete "$TUNNEL_NAME" > /dev/null 2>&1

        # Inicia bridge socat (UDP→TCP)
        pm2 start "$SOCAT_SCRIPT" --name "$SOCAT_NAME" > /dev/null 2>&1
        sleep 1

        # ✅ Sintaxe correta com -- para passar args ao bore
        pm2 start bore --name "$TUNNEL_NAME" -- local $PROXY_PORT --to bore.pub

        echo -e "\n${GREEN}🚀 UDP Tunnel '${TUNNEL_NAME}' is running!${NC}"
        echo -e "${YELLOW}ℹ️  socat bridge: UDP:${PORT} → TCP:${PROXY_PORT} → bore${NC}"

    else
        pm2 delete "$TUNNEL_NAME" > /dev/null 2>&1

        # ✅ Sintaxe correta com --
        pm2 start bore --name "$TUNNEL_NAME" -- local $PORT --to bore.pub

        echo -e "\n${GREEN}🚀 TCP Tunnel '${TUNNEL_NAME}' is running!${NC}"
    fi

    echo -e "${YELLOW}⏳ Fetching public address...${NC}"

    for i in {1..5}; do
        sleep 2
        PUB_ADDR=$(fetch_address "$TUNNEL_NAME")
        if [ -n "$PUB_ADDR" ]; then break; fi
    done

    if [ -n "$PUB_ADDR" ]; then
        echo -e "${CYAN}🔗 Public Address: ${PURPLE}http://$PUB_ADDR${NC}"
    else
        echo -e "${RED}⚠️ Address not found yet. Check Menu [3] in a moment.${NC}"
    fi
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
            ADDR=$(fetch_address "$T")
            STATUS=$(pm2 jlist 2>/dev/null | grep -oP "(?<=\"name\":\"$T\").*?\"status\":\"\K[^\"]+" | head -n 1)

            if echo "$T" | grep -q "\-udp\-"; then
                PROTO_LABEL="${YELLOW}UDP${NC}"
                PORT_NUM=$(echo "$T" | grep -oP '[0-9]+$')
                SOCAT_STATUS=$(pm2 jlist 2>/dev/null | grep -oP "(?<=\"name\":\"socat-${PORT_NUM}\").*?\"status\":\"\K[^\"]+" | head -n 1)
                echo -e "${YELLOW}Name:${NC} $T | ${YELLOW}Status:${NC} ${GREEN}${STATUS}${NC} | ${YELLOW}Protocol:${NC} ${PROTO_LABEL}"
                echo -e "${YELLOW}Socat Bridge:${NC} socat-${PORT_NUM} | ${YELLOW}Status:${NC} ${GREEN}${SOCAT_STATUS:-unknown}${NC}"
            else
                PROTO_LABEL="${CYAN}TCP${NC}"
                echo -e "${YELLOW}Name:${NC} $T | ${YELLOW}Status:${NC} ${GREEN}${STATUS}${NC} | ${YELLOW}Protocol:${NC} ${PROTO_LABEL}"
            fi

            echo -e "${GREEN}Address:${NC} ${ADDR:-"${RED}Detecting/Offline${NC}"}"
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

    read -p "❌ Enter the port of the tunnel to delete: " PORT
    TUNNEL_NAME="tunnel-${PROTOCOL}-${PORT}"

    pm2 delete "$TUNNEL_NAME" > /dev/null 2>&1

    if [ "$PROTOCOL" = "udp" ]; then
        pm2 delete "socat-${PORT}" > /dev/null 2>&1
        rm -f "/tmp/socat-udp-${PORT}.sh"
        echo -e "${GREEN}✅ UDP Tunnel '${TUNNEL_NAME}' + socat bridge removed.${NC}"
    else
        echo -e "${GREEN}✅ TCP Tunnel '${TUNNEL_NAME}' removed.${NC}"
    fi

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
