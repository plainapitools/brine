package brinehunt

import (
	"errors"
	"sort"
	"testing"

	"gno.land/p/brine/v0"
	"gno.land/p/nt/avl/v0"
	"gno.land/p/nt/bptree/v0"
)

// ordered is what avl.Tree and bptree.BPTree have in common.
type ordered interface {
	Size() int
	Has(key string) bool
	Get(key string) any
	GetByIndex(index int) (key string, value any)
	Iterate(start, end string, cb bptree.IterCbFn) bool
	Set(key string, value any) (updated bool)
	Remove(key string) (value any, removed bool)
}

type avlAdapter struct{ t *avl.Tree }

func (a avlAdapter) Size() int                 { return a.t.Size() }
func (a avlAdapter) Has(k string) bool         { return a.t.Has(k) }
func (a avlAdapter) Get(k string) any          { return a.t.Get(k) }
func (a avlAdapter) GetByIndex(i int) (string, any) { return a.t.GetByIndex(i) }
func (a avlAdapter) Iterate(s, e string, cb bptree.IterCbFn) bool {
	return a.t.Iterate(s, e, func(k string, v any) bool { return cb(k, v) })
}
func (a avlAdapter) Set(k string, v any) bool         { return a.t.Set(k, v) }
func (a avlAdapter) Remove(k string) (any, bool)      { return a.t.Remove(k) }

type mapState struct {
	tree  ordered
	model map[string]int
}

func keyOf(i int) string { return "k" + itoa2(i) }

func itoa2(i int) string {
	if i < 10 {
		return string(rune('0' + i))
	}
	return string(rune('0'+i/10)) + string(rune('0'+i%10))
}

func (s *mapState) check() error {
	keys := make([]string, 0, len(s.model))
	for k := range s.model {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	if s.tree.Size() != len(keys) {
		return errors.New("size " + itoa2(s.tree.Size()) + " != model " + itoa2(len(keys)))
	}
	for i, k := range keys {
		gk, gv := s.tree.GetByIndex(i)
		if gk != k || gv.(int) != s.model[k] {
			return errors.New("GetByIndex(" + itoa2(i) + ") = " + gk + " want " + k)
		}
	}
	var seen []string
	s.tree.Iterate("", "", func(k string, v any) bool { seen = append(seen, k); return false })
	if len(seen) != len(keys) {
		return errors.New("Iterate saw " + itoa2(len(seen)) + " keys, want " + itoa2(len(keys)))
	}
	for i := range keys {
		if seen[i] != keys[i] {
			return errors.New("Iterate order wrong at " + itoa2(i))
		}
	}
	return nil
}

func mapMachine(mk func() ordered, nkeys int) brine.Machine {
	arg := brine.Int(0, nkeys-1)
	return brine.Machine{
		Init: func() any { return &mapState{tree: mk(), model: map[string]int{}} },
		Cmds: []brine.Cmd{
			{Name: "set", Arg: brine.Zip(arg, brine.Int(0, 9)), Run: func(st any, a any) error {
				s, p := st.(*mapState), a.([]any)
				k, v := keyOf(p[0].(int)), p[1].(int)
				_, existed := s.model[k]
				s.model[k] = v
				if upd := s.tree.Set(k, v); upd != existed {
					return errors.New("Set(" + k + ") updated=" + boolS(upd) + " want " + boolS(existed))
				}
				return nil
			}},
			{Name: "remove", Arg: arg, Run: func(st any, a any) error {
				s := st.(*mapState)
				k := keyOf(a.(int))
				want, existed := s.model[k]
				delete(s.model, k)
				v, ok := s.tree.Remove(k)
				if ok != existed || (ok && v.(int) != want) {
					return errors.New("Remove(" + k + ") = " + boolS(ok) + " want " + boolS(existed))
				}
				return nil
			}},
			{Name: "get", Arg: arg, Run: func(st any, a any) error {
				s := st.(*mapState)
				k := keyOf(a.(int))
				want, existed := s.model[k]
				if s.tree.Has(k) != existed {
					return errors.New("Has(" + k + ") wrong")
				}
				if existed && s.tree.Get(k).(int) != want {
					return errors.New("Get(" + k + ") wrong")
				}
				return nil
			}},
		},
		Invariant: func(st any) error { return st.(*mapState).check() },
		MaxCmds:   60,
	}
}

func boolS(b bool) string {
	if b {
		return "true"
	}
	return "false"
}

func hunt(t *testing.T, name string, m brine.Machine, seeds, runs int) {
	for s := 0; s < seeds; s++ {
		res := brine.CheckMachine(m, brine.Config{Seed: uint64(s * 1000), Runs: runs, MaxSize: 60})
		if !res.Passed {
			t.Errorf("%s seed %d:\n%s", name, s*1000, res.Report())
			return
		}
	}
}

func TestAVLvsMap(t *testing.T) {
	hunt(t, "avl", mapMachine(func() ordered { return avlAdapter{avl.NewTree()} }, 12), 5, 200)
}

func TestBPTreeVsMap(t *testing.T) {
	for _, f := range []int{4, 5, 6, 8} {
		fan := f
		hunt(t, "bptree fanout "+itoa2(fan), mapMachine(func() ordered { return bptree.NewBPTreeN(fan) }, 40), 3, 200)
	}
}
