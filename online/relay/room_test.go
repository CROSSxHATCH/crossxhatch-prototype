package main

import (
	"net"
	"net/netip"
	"testing"
)

func TestRollbackProxyRejectsTwoRoomsOnOneMachine(t *testing.T) {
	first := openTestUDP(t, 0)
	second := openTestUDP(t, 0)
	hostPort := first.LocalAddr().(*net.UDPAddr).AddrPort().Port()
	guestPort := second.LocalAddr().(*net.UDPAddr).AddrPort().Port()
	first.Close()
	second.Close()

	hostProxy, err := bindRollbackProxy(guestPort, hostPort)
	if err != nil {
		t.Fatal(err)
	}
	defer hostProxy.Close()

	if guestProxy, err := bindRollbackProxy(hostPort, guestPort); err == nil {
		guestProxy.Close()
		t.Fatal("a second relay helper took the host game's rollback port")
	}
	openTestUDP(t, hostPort)
}

func openTestUDP(t *testing.T, port uint16) *net.UDPConn {
	t.Helper()
	addr := net.UDPAddrFromAddrPort(netip.AddrPortFrom(loopback, port))
	socket, err := net.ListenUDP("udp4", addr)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { socket.Close() })
	return socket
}
