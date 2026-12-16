// Print the candidate paths Docker would include in its build context.
package main

import (
	"fmt"
	"log"
	"os"

	"github.com/moby/patternmatcher"
	"github.com/moby/patternmatcher/ignorefile"
)

func main() {
	f, err := os.Open(os.Args[1])
	if err != nil {
		log.Fatal(err)
	}
	defer f.Close()
	patterns, err := ignorefile.ReadAll(f)
	if err != nil {
		log.Fatal(err)
	}
	matcher, err := patternmatcher.New(patterns)
	if err != nil {
		log.Fatal(err)
	}
	for _, path := range os.Args[2:] {
		ignored, err := matcher.MatchesOrParentMatches(path)
		if err != nil {
			log.Fatal(err)
		}
		if !ignored {
			fmt.Println(path)
		}
	}
}
