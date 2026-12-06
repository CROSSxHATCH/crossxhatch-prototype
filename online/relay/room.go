package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"
)

const (
	tcpFrame     = 1
	udpFrame     = 2
	openTCPFrame = 3
	maxFrameSize = 64 * 1024
	gameTimeout  = 45 * time.Second
)

var (
	roomCode = regexp.MustCompile(`^[A-HJ-NP-Z2-9]{4}$`)
	loopback = netip.MustParseAddr("127.0.0.1")
)

type roomInfo struct {
	Code  string `json:"code"`
	Token string `json:"token"`
}

func relayURL(address string) (string, error) {
	if address == "" {
		return "", errors.New("Online relay is unavailable in this build.")
	}
	parsed, err := url.Parse(address)
	if err != nil || parsed.Hostname() == "" || parsed.User != nil || parsed.RawQuery != "" ||
		parsed.Fragment != "" || strings.Trim(parsed.Path, "/") != "" {
		return "", errors.New("Expected the relay's HTTPS base URL.")
	}
	isLocal := parsed.Hostname() == "localhost" || parsed.Hostname() == "127.0.0.1"
	if parsed.Scheme != "https" && !(parsed.Scheme == "http" && isLocal) {
		return "", errors.New("Use HTTPS for a remote relay.")
	}
	return strings.TrimRight(parsed.String(), "/"), nil
}

func createRoom(ctx context.Context, base string) (roomInfo, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodPost, base+"/rooms", nil)
	if err != nil {
		return roomInfo{}, err
	}
	request.Header.Set("User-Agent", "IKEMEN-Relay/1")
	response, err := (&http.Client{Timeout: 12 * time.Second}).Do(request)
	if err != nil {
		return roomInfo{}, fmt.Errorf("could not reach the relay: %w", err)
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusCreated {
		return roomInfo{}, responseError(response)
	}
	var info roomInfo
	if err := json.NewDecoder(io.LimitReader(response.Body, 16<<10)).Decode(&info); err != nil ||
		!roomCode.MatchString(info.Code) || info.Token == "" {
		return roomInfo{}, errors.New("Invalid room response from the relay.")
	}
	return info, nil
}

func responseError(response *http.Response) error {
	var body struct {
		Error string `json:"error"`
	}
	if json.NewDecoder(io.LimitReader(response.Body, 16<<10)).Decode(&body) == nil && body.Error != "" {
		return errors.New(body.Error)
	}
	return fmt.Errorf("relay returned HTTP %d", response.StatusCode)
}

func runRoom(ctx context.Context, address string, request command, publish func(string, string, string)) error {
	base, err := relayURL(address)
	if err != nil {
		return err
	}
	if request.Port < 1 || request.Port > 65535 || (request.Action != "host" && request.Action != "join") {
		return errors.New("Invalid online room request or netplay port.")
	}
	hosting := request.Action == "host"
	// v1.0.0 uses fixed rollback ports. The helper binds the port for the
	// opposing player and leaves this player's port available for the game.
	proxyUDPPort, gameUDPPort := uint16(7600), uint16(7550)
	if hosting {
		proxyUDPPort, gameUDPPort = gameUDPPort, proxyUDPPort
	}
	udp, err := bindRollbackProxy(proxyUDPPort, gameUDPPort)
	if err != nil {
		return err
	}
	defer udp.Close()

	info := roomInfo{Code: request.Code}
	if hosting {
		info, err = createRoom(ctx, base)
		if err != nil {
			return err
		}
	}
	if !roomCode.MatchString(info.Code) {
		return errors.New("Enter the room code.")
	}

	var listener *net.TCPListener
	if !hosting {
		listener, err = net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IP(loopback.AsSlice()), Port: request.Port})
		if err != nil {
			return fmt.Errorf("could not open local netplay port %d: %w", request.Port, err)
		}
		defer listener.Close()
		stop := context.AfterFunc(ctx, func() { listener.Close() })
		defer stop()
	}

	endpoint := "ws" + strings.TrimPrefix(base, "http") + "/rooms/" + info.Code + "/" + request.Action
	headers := http.Header{}
	headers.Set("User-Agent", "IKEMEN-Relay/1")
	if hosting {
		headers.Set("Authorization", "Bearer "+info.Token)
	}
	dialContext, cancelDial := context.WithTimeout(ctx, 12*time.Second)
	socket, response, err := websocket.Dial(dialContext, endpoint, &websocket.DialOptions{HTTPHeader: headers})
	cancelDial()
	if err != nil {
		if response != nil && response.Body != nil && response.StatusCode != http.StatusSwitchingProtocols {
			return responseError(response)
		}
		return fmt.Errorf("could not open the relay connection: %w", err)
	}
	defer socket.CloseNow()
	socket.SetReadLimit(maxFrameSize)
	if hosting {
		publish("waiting", info.Code, "")
	}
	if err := waitForPeer(ctx, socket); err != nil {
		return err
	}
	publish("ready", info.Code, "")

	gameContext, cancelGame := context.WithTimeout(ctx, gameTimeout)
	defer cancelGame()
	var tcp net.Conn
	if hosting {
		tcp, err = openHostGame(gameContext, socket, request.Port)
	} else {
		_ = listener.SetDeadline(time.Now().Add(gameTimeout))
		tcp, err = listener.AcceptTCP()
		if err == nil {
			_ = listener.Close()
			if err = socket.Write(gameContext, websocket.MessageBinary, []byte{openTCPFrame}); err != nil {
				tcp.Close()
			}
		}
	}
	if err != nil {
		return fmt.Errorf("could not connect to the local game: %w", err)
	}
	defer tcp.Close()
	return proxyGame(ctx, socket, tcp, udp, netip.AddrPortFrom(loopback, gameUDPPort))
}

func bindRollbackProxy(proxyPort, gamePort uint16) (*net.UDPConn, error) {
	// Check the same wildcard bind that GGPO will use. Hold the probe until
	// after binding the proxy so two helpers cannot each take the other's port
	// in the unexpected event someone runs two instances to play with themself.
	gameAddress := net.JoinHostPort("0.0.0.0", strconv.Itoa(int(gamePort)))
	probe, err := net.ListenPacket("udp", gameAddress)
	if err != nil {
		return nil, rollbackPortError(gamePort, err)
	}
	defer probe.Close()

	proxyAddress := net.UDPAddrFromAddrPort(netip.AddrPortFrom(loopback, proxyPort))
	proxy, err := net.ListenUDP("udp4", proxyAddress)
	if err != nil {
		return nil, rollbackPortError(proxyPort, err)
	}
	return proxy, nil
}

func rollbackPortError(port uint16, err error) error {
	return fmt.Errorf("could not open rollback UDP port %d:\\n%w\\n\\nFor two instances on this machine, use direct IP (127.0.0.1).", port, err)
}

func waitForPeer(ctx context.Context, socket *websocket.Conn) error {
	kind, data, err := socket.Read(ctx)
	if err != nil {
		return err
	}
	var event struct {
		State string `json:"state"`
	}
	if kind != websocket.MessageText || json.Unmarshal(data, &event) != nil || event.State != "ready" {
		return errors.New("Unexpected room response from the relay.")
	}
	return nil
}

func openHostGame(ctx context.Context, socket *websocket.Conn, port int) (net.Conn, error) {
	kind, frame, err := socket.Read(ctx)
	if err != nil {
		return nil, err
	}
	if kind != websocket.MessageBinary || len(frame) != 1 || frame[0] != openTCPFrame {
		return nil, errors.New("Expected the guest to open its netplay connection.")
	}
	dialer := net.Dialer{Timeout: time.Second}
	ticker := time.NewTicker(100 * time.Millisecond)
	defer ticker.Stop()
	for {
		tcp, err := dialer.DialContext(ctx, "tcp4", net.JoinHostPort(loopback.String(), strconv.Itoa(port)))
		if err == nil {
			return tcp, nil
		}
		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-ticker.C:
		}
	}
}

func proxyGame(ctx context.Context, socket *websocket.Conn, tcp net.Conn, udp *net.UDPConn, gameUDP netip.AddrPort) error {
	ctx, cancel := context.WithCancel(ctx)
	var pumps sync.WaitGroup
	stopped := make(chan error, 3)
	start := func(pump func() error) {
		pumps.Add(1)
		go func() {
			defer pumps.Done()
			stopped <- pump()
		}()
	}
	start(func() error {
		frame := make([]byte, 8193)
		frame[0] = tcpFrame
		for {
			count, err := tcp.Read(frame[1:])
			if count > 0 {
				if writeErr := socket.Write(ctx, websocket.MessageBinary, frame[:count+1]); writeErr != nil {
					return writeErr
				}
			}
			if err != nil {
				return err
			}
		}
	})
	start(func() error {
		frame := make([]byte, maxFrameSize)
		frame[0] = udpFrame
		for {
			count, source, err := udp.ReadFromUDPAddrPort(frame[1:])
			if err != nil {
				return err
			}
			if count > 0 && source == gameUDP {
				if err := socket.Write(ctx, websocket.MessageBinary, frame[:count+1]); err != nil {
					return err
				}
			}
		}
	})
	start(func() error {
		for {
			kind, frame, err := socket.Read(ctx)
			if err != nil {
				return err
			}
			if kind != websocket.MessageBinary || len(frame) < 2 {
				return errors.New("Invalid game traffic from the relay.")
			}
			switch frame[0] {
			case tcpFrame:
				_, err = tcp.Write(frame[1:])
			case udpFrame:
				_, err = udp.WriteToUDPAddrPort(frame[1:], gameUDP)
			default:
				return errors.New("Unrecognized game traffic from the relay.")
			}
			if err != nil {
				return err
			}
		}
	})
	err := <-stopped
	cancel()
	_ = tcp.Close()
	_ = udp.Close()
	_ = socket.CloseNow()
	pumps.Wait()
	if errors.Is(err, io.EOF) || websocket.CloseStatus(err) == websocket.StatusGoingAway {
		return nil
	}
	return err
}
