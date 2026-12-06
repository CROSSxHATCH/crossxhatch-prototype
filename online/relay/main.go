package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"time"
)

// Release builds set the endpoint with the Go linker.
var relayEndpoint string

type command struct {
	ID     int    `json:"id"`
	Action string `json:"action"`
	Code   string `json:"code"`
	Port   int    `json:"port"`
}

type status struct {
	ID      int    `json:"id"`
	State   string `json:"state"`
	Code    string `json:"code,omitempty"`
	Message string `json:"message,omitempty"`
}

func main() {
	os.Exit(run())
}

func run() int {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "Usage: ikemen-relay <IKEMEN launcher> [engine arguments]")
		return 2
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	engine := exec.CommandContext(ctx, os.Args[1], os.Args[2:]...)
	engine.Stdin, engine.Stdout, engine.Stderr = os.Stdin, os.Stdout, os.Stderr

	directory, err := os.MkdirTemp("", "ikemen-relay-")
	if err != nil {
		log.Printf("Online rooms unavailable: %v", err)
	} else {
		defer os.RemoveAll(directory)
		bridgeContext, cancelBridge := context.WithCancel(ctx)
		bridgeDone := make(chan struct{})
		go func() {
			defer close(bridgeDone)
			serveBridge(bridgeContext, directory, relayEndpoint)
		}()
		defer func() {
			cancelBridge()
			<-bridgeDone
		}()
		engine.Env = append(os.Environ(), "IKEMEN_RELAY_BRIDGE="+directory)
	}

	if err := engine.Run(); err != nil {
		var exit *exec.ExitError
		if errors.As(err, &exit) && exit.ExitCode() >= 0 {
			return exit.ExitCode()
		}
		log.Print(err)
		return 1
	}
	return 0
}

func serveBridge(ctx context.Context, directory, address string) {
	var lastID int
	stopSession := func() {}
	defer func() { stopSession() }()
	ticker := time.NewTicker(50 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
		}
		data, err := os.ReadFile(filepath.Join(directory, "command.json"))
		var request command
		if err != nil || json.Unmarshal(data, &request) != nil || request.ID <= lastID {
			continue
		}
		lastID = request.ID
		stopSession()
		if request.Action == "stop" {
			continue
		}
		session, cancel := context.WithCancel(ctx)
		done := make(chan struct{})
		stopSession = func() {
			cancel()
			<-done
		}
		go func() {
			defer close(done)
			publish := func(state, code, message string) {
				if session.Err() == nil {
					if err := writeStatus(directory, status{request.ID, state, code, message}); err != nil {
						log.Printf("Online status: %v", err)
					}
				}
			}
			publish("connecting", "", "")
			if err := runRoom(session, address, request, publish); err != nil {
				publish("ended", "", err.Error())
			} else {
				publish("ended", "", "Online room closed.")
			}
		}()
	}
}

func writeStatus(directory string, value status) error {
	data, err := json.Marshal(value)
	if err != nil {
		return err
	}
	temporary := filepath.Join(directory, "status.tmp")
	if err := os.WriteFile(temporary, data, 0600); err != nil {
		return err
	}
	return os.Rename(temporary, filepath.Join(directory, "status.json"))
}
