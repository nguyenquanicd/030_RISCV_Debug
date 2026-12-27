// =============================================================================
// File        : rvdbg_ocd_dpi.cpp - remote_bitbang server for the system testbench (TEST-034)
// Project     : VLSIT_OPEN_IP_CORE
// Description : One client (OpenOCD) on 127.0.0.1, port chosen by the system. ocd_next() returns the next
//               pin character without waiting, so the simulation keeps running between commands. TDO
//               answers are sent when no more input is waiting. Every character is written to a trace with
//               the number of testbench ticks since the previous one; a trace can be played back without
//               OpenOCD (same stimulus at the same simulation time).
// =============================================================================
#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
typedef SOCKET sock_t;
static bool would_block() { return WSAGetLastError() == WSAEWOULDBLOCK; }
static void set_nonblock(sock_t s) { u_long on = 1; ioctlsocket(s, FIONBIO, &on); }
static void close_sock(sock_t s) { closesocket(s); }
#else
#include <arpa/inet.h>
#include <cerrno>
#include <fcntl.h>
#include <netinet/tcp.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <unistd.h>
typedef int sock_t;
static const sock_t INVALID_SOCKET = -1;
static bool would_block() { return errno == EAGAIN || errno == EWOULDBLOCK; }
static void set_nonblock(sock_t s) { fcntl(s, F_SETFL, fcntl(s, F_GETFL, 0) | O_NONBLOCK); }
static void close_sock(sock_t s) { close(s); }
#endif
#include <cstdio>
#include <string>

namespace {
sock_t client = INVALID_SOCKET;
FILE *trace = nullptr;
bool replay = false, closed = false;
char rx[4096];
int rx_len = 0, rx_pos = 0;
std::string tx;
long long gap = 0;          // ticks since the last character
long long rp_gap = -1;      // replay: ticks before the next character
int rp_char = 0, rp_bit = -1;

void send_all() {
    size_t done = 0;
    while (done < tx.size() && !closed) {
        int n = send(client, tx.data() + done, static_cast<int>(tx.size() - done), 0);
        if (n > 0) done += static_cast<size_t>(n);
        else if (!would_block()) closed = true;
    }
    tx.clear();
}
void rp_load() {            // trace line: <gap> <character> [<TDO bit>]
    char line[64];
    rp_gap = -1;
    if (!fgets(line, sizeof line, trace)) { closed = true; return; }
    char c = 0, b = 0;
    int n = sscanf(line, "%lld %c %c", &rp_gap, &c, &b);
    if (n < 2) { closed = true; return; }
    rp_char = c;
    rp_bit = (n == 3) ? b - '0' : -1;
}
}  // namespace

// Returns 0 when the client is connected (or the trace is open), 1 on error.
extern "C" int ocd_open(const char *trace_path, const char *port_path, int is_replay, int wait_sec) {
    replay = is_replay != 0;
    trace = fopen(trace_path, replay ? "r" : "w");
    if (!trace) return 1;
    if (replay) { rp_load(); return 0; }
#ifdef _WIN32
    WSADATA wsa;
    if (WSAStartup(MAKEWORD(2, 2), &wsa)) return 1;
#endif
    sock_t srv = socket(AF_INET, SOCK_STREAM, 0);
    if (srv == INVALID_SOCKET) return 1;
    sockaddr_in a{};
    a.sin_family = AF_INET;
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    a.sin_port = 0;
    socklen_t len = sizeof a;
    if (bind(srv, reinterpret_cast<sockaddr *>(&a), sizeof a) || listen(srv, 1) ||
        getsockname(srv, reinterpret_cast<sockaddr *>(&a), &len)) return 1;
    FILE *f = fopen(port_path, "w");
    if (!f) return 1;
    fprintf(f, "%d\n", ntohs(a.sin_port));
    fclose(f);
    fd_set set;
    FD_ZERO(&set);
    FD_SET(srv, &set);
    timeval tv{wait_sec, 0};
    if (select(static_cast<int>(srv) + 1, &set, nullptr, nullptr, &tv) != 1) { close_sock(srv); return 1; }
    client = accept(srv, nullptr, nullptr);
    close_sock(srv);
    if (client == INVALID_SOCKET) return 1;
    int on = 1;
    setsockopt(client, IPPROTO_TCP, TCP_NODELAY, reinterpret_cast<const char *>(&on), sizeof on);
    set_nonblock(client);
    return 0;
}

// Called once per tick. Returns the next character, -1 = none now, -2 = end of the connection or trace.
extern "C" int ocd_next() {
    if (replay) {
        if (closed) return -2;
        if (gap++ < rp_gap) return -1;
        gap = 0;
        return rp_char;
    }
    if (rx_pos == rx_len && !closed) {
        if (!tx.empty()) send_all();
        int n = recv(client, rx, sizeof rx, 0);
        rx_pos = 0;
        rx_len = n > 0 ? n : 0;
        if (n == 0 || (n < 0 && !would_block())) closed = true;
    }
    if (rx_pos == rx_len) { gap++; return closed ? -2 : -1; }
    char c = rx[rx_pos++];
    fprintf(trace, c == 'R' ? "%lld %c " : "%lld %c\n", gap, c);
    gap = 0;
    return static_cast<unsigned char>(c);
}

// TDO answer to 'R'. Live: sends it. Replay: returns 1 when it differs from the recorded answer.
extern "C" int ocd_reply(int bit) {
    if (replay) return rp_bit >= 0 && rp_bit != bit;
    fprintf(trace, "%d\n", bit);
    tx.push_back(bit ? '1' : '0');
    if (tx.size() >= 1024) send_all();
    return 0;
}
// Replay: moves to the next trace line (after the character was used).
extern "C" void ocd_advance() { if (replay) rp_load(); }

extern "C" void ocd_close() {
    if (client != INVALID_SOCKET) { if (!closed) send_all(); close_sock(client); client = INVALID_SOCKET; }
    if (trace) { fclose(trace); trace = nullptr; }
}
