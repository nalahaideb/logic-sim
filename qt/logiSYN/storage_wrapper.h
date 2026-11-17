#ifndef STORAGE_WRAPPER_H
#define STORAGE_WRAPPER_H
#include <cstddef>
#include <string>
#include <vector>
#include "Net.h"

//carries every non-BuiltinGate canvas part from QML -> QT (flip-flops, latches and the
//complex components). Pin order is the core's pin order (see the headers named below).
struct StorageWrapper
{
    //"dff" / "tff"      inputs {D or T, CLK[, SET, RESET]}         outputs {Q, QN}  (FlipFlop.h)
    //"jkff" / "srff"    inputs {J,K or S,R, CLK[, SET, RESET]}     outputs {Q, QN}  (FlipFlop.h)
    //"latch"            inputs {D, EN}                             outputs {Q, QN}  (Latch.h)
    //"adder"            inputs {A0..An-1, B0..Bn-1, CIN}           outputs {S0..Sn-1, COUT} (Adder.h)
    //"mux"              inputs {D0[..], ..., S0..Sk-1}             outputs {Y0..Yb-1} (Mux.h)
    //"shifter"          inputs {D0..Dn-1, S0..Sk-1}                outputs {Y0..Yn-1} (Shifter.h)
    //"register"         inputs {D0..Dn-1, CLK, EN, RESET, OE}      outputs {Q0..Qn-1} (Register.h)
    std::string kind;
    std::vector< Net * > inputs;
    std::vector< Net * > outputs;

    //settings from the canvas (only the ones the kind uses matter)
    std::size_t size = 1;        //adder / shifter / register bits
    std::size_t width = 2;       //mux data inputs
    std::size_t bit_width = 1;   //mux bits per data input
    std::string op = "sll";      //shifter: "sll", "srl", "sra", "rol", "ror"
    bool falling = false;        //flip-flops / register: load on the falling clock edge
};
#endif // STORAGE_WRAPPER_H
