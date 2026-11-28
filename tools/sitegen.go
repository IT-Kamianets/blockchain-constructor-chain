//go:build ignore

// Command sitegen writes docs/chain.json, the settings of the chain's website,
// from chain.yaml, so the website never disagrees with the chain.
//
//	go run tools/sitegen.go -network local -rpc http://localhost:26657 -rest http://localhost:1317
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"

	"github.com/IT-Kamianets/blockchain-chain/spec"
)

type coin struct {
	Name     string `json:"name"`
	Symbol   string `json:"symbol"`
	Base     string `json:"base"`
	Display  string `json:"display"`
	Exponent uint32 `json:"exponent"`
}

type site struct {
	ChainID     string `json:"chainId"`
	Name        string `json:"name"`
	Description string `json:"description"`
	Prefix      string `json:"prefix"`
	Coin        coin   `json:"coin"`
	RPC         string `json:"rpc"`
	REST        string `json:"rest"`
	GasPrice    string `json:"gasPrice"`
	Repository  string `json:"repository"`
	Network     string `json:"network"`
}

func main() {
	file := flag.String("f", "chain.yaml", "chain spec")
	network := flag.String("network", "local", "network of the spec")
	rpc := flag.String("rpc", "http://localhost:26657", "public CometBFT RPC address")
	rest := flag.String("rest", "http://localhost:1317", "public REST address")
	gas := flag.String("gas-price", "0.025", "gas price in the native coin, for wallets")
	repo := flag.String("repo", "https://github.com/IT-Kamianets/blockchain-constructor-chain", "repository of the chain")
	out := flag.String("o", "docs/chain.json", "file to write")
	flag.Parse()

	s, err := spec.Load(*file)
	if err != nil {
		fail(err)
	}
	r, err := s.Resolve(*network)
	if err != nil {
		fail(err)
	}
	bz, err := json.MarshalIndent(site{
		ChainID:     r.ChainID,
		Name:        r.Name,
		Description: r.Description,
		Prefix:      r.Prefix,
		Coin:        coin{Name: r.Coin.Name, Symbol: r.Coin.Symbol, Base: r.Coin.Base, Display: r.Coin.Display, Exponent: r.Coin.Exponent},
		RPC:         *rpc,
		REST:        *rest,
		GasPrice:    *gas,
		Repository:  *repo,
		Network:     r.Network,
	}, "", "  ")
	if err != nil {
		fail(err)
	}
	if err := os.WriteFile(*out, append(bz, '\n'), 0o644); err != nil {
		fail(err)
	}
	fmt.Println("wrote", *out)
}

func fail(err error) {
	fmt.Fprintln(os.Stderr, err)
	os.Exit(1)
}
