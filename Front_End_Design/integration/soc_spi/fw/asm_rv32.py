#!/usr/bin/env python3
"""
Lightweight 2-pass RV32I + Zicsr + Zmmul Assembler for riscv_spi_soc_top.
Generates $readmemh-compatible memfile.hex (2048 x 32-bit words = 8 KB) and
a human-readable disassembly/address listing (.lst).
"""

import re
import sys
from pathlib import Path

REG_MAP = {f"x{i}": i for i in range(32)}
REG_MAP.update({
    "zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4,
    "t0": 5, "t1": 6, "t2": 7,
    "s0": 8, "fp": 8, "s1": 9,
    "a0": 10, "a1": 11, "a2": 12, "a3": 13, "a4": 14, "a5": 15, "a6": 16, "a7": 17,
    "s2": 18, "s3": 19, "s4": 20, "s5": 21, "s6": 22, "s7": 23,
    "s8": 24, "s9": 25, "s10": 26, "s11": 27,
    "t3": 28, "t4": 29, "t5": 30, "t6": 31,
})

CSR_MAP = {
    "mstatus":  0x300,
    "mie":      0x304,
    "mtvec":    0x305,
    "mscratch": 0x340,
    "mepc":     0x341,
    "mcause":   0x342,
    "mtval":    0x343,
    "mip":      0x344,
}


def parse_reg(tok: str) -> int:
    t = tok.strip().lower()
    if t not in REG_MAP:
        raise ValueError(f"Unknown register: {tok}")
    return REG_MAP[t]


def parse_csr(tok: str) -> int:
    t = tok.strip().lower()
    if t in CSR_MAP:
        return CSR_MAP[t]
    return parse_int(t)


def parse_int(tok: str) -> int:
    return int(tok.strip(), 0)


def parse_mem_op(tok: str):
    m = re.match(r"^\s*([+-]?(?:0x[0-9a-fA-F]+|\d+))\s*\(\s*([a-zA-Z0-9_]+)\s*\)\s*$", tok)
    if not m:
        raise ValueError(f"Invalid memory operand: {tok}")
    return parse_int(m.group(1)), parse_reg(m.group(2))


def mask(val: int, bits: int) -> int:
    return val & ((1 << bits) - 1)


def check_signed(val: int, bits: int, ctx: str):
    lo = -(1 << (bits - 1))
    hi = (1 << (bits - 1)) - 1
    if not (lo <= val <= hi):
        raise ValueError(f"{ctx}: signed immediate {val} out of {bits}-bit range [{lo}, {hi}]")


def enc_r(funct7, rs2, rs1, funct3, rd, opcode=0x33):
    return ((funct7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_i(imm, rs1, funct3, rd, opcode):
    check_signed(imm, 12, f"I-type op=0x{opcode:02x}")
    return (mask(imm, 12) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_s(imm, rs2, rs1, funct3, opcode=0x23):
    check_signed(imm, 12, "S-type")
    u = mask(imm, 12)
    return ((u >> 5) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | ((u & 0x1F) << 7) | (opcode & 0x7F)


def enc_b(offset, rs2, rs1, funct3, opcode=0x63):
    if offset % 2 != 0:
        raise ValueError(f"Branch offset {offset} not 2-byte aligned")
    check_signed(offset, 13, "B-type")
    u = mask(offset, 13)
    b12   = (u >> 12) & 0x1
    b10_5 = (u >> 5) & 0x3F
    b4_1  = (u >> 1) & 0xF
    b11   = (u >> 11) & 0x1
    return (b12 << 31) | (b10_5 << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | (b4_1 << 8) | (b11 << 7) | (opcode & 0x7F)


def enc_u(imm20, rd, opcode):
    return ((imm20 & 0xFFFFF) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_j(offset, rd, opcode=0x6F):
    if offset % 2 != 0:
        raise ValueError(f"JAL offset {offset} not 2-byte aligned")
    check_signed(offset, 21, "J-type")
    u = mask(offset, 21)
    b20    = (u >> 20) & 0x1
    b10_1  = (u >> 1) & 0x3FF
    b11    = (u >> 11) & 0x1
    b19_12 = (u >> 12) & 0xFF
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | \
           ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_csr(csr, rs1_or_uimm, funct3, rd):
    return ((csr & 0xFFF) << 20) | ((rs1_or_uimm & 0x1F) << 15) | \
           ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | 0x73


def split_imm32(val: int):
    v = val & 0xFFFFFFFF
    lo = v & 0xFFF
    if lo >= 0x800:
        lo -= 0x1000
    hi = ((v - lo) >> 12) & 0xFFFFF
    return hi, lo


def expand_pseudo(op: str, args: list, orig: str):
    """Expand pseudo-instructions into concrete instructions (fixed word count in Pass 1)."""
    if op == "nop":
        return [("addi", ["x0", "x0", "0"], orig)]
    if op == "mv":
        return [("addi", [args[0], args[1], "0"], orig)]
    if op == "li":
        rd = args[0]
        val = parse_int(args[1]) & 0xFFFFFFFF
        sval = val - 0x100000000 if val >= 0x80000000 else val
        if -2048 <= sval <= 2047:
            return [("addi", [rd, "x0", str(sval)], orig)]
        hi, lo = split_imm32(val)
        out = [("lui", [rd, hex(hi)], orig)]
        if lo != 0:
            out.append(("addi", [rd, rd, str(lo)], f"  (li lo={lo})"))
        return out
    if op == "la":
        # Fixed 2-word expansion using label absolute address (resolved in Pass 2)
        rd, sym = args[0], args[1]
        return [
            ("__la_hi", [rd, sym], orig),
            ("__la_lo", [rd, sym], f"  (la lo {sym})"),
        ]
    if op == "j":
        return [("jal", ["x0", args[0]], orig)]
    if op == "call":
        return [("jal", ["ra", args[0]], orig)]
    if op == "ret":
        return [("jalr", ["x0", "0(ra)"], orig)]
    if op == "beqz":
        return [("beq", [args[0], "x0", args[1]], orig)]
    if op == "bnez":
        return [("bne", [args[0], "x0", args[1]], orig)]
    if op == "csrr":
        return [("csrrs", [args[0], args[1], "x0"], orig)]
    if op == "csrw":
        return [("csrrw", ["x0", args[0], args[1]], orig)]
    if op == "csrs":
        return [("csrrs", ["x0", args[0], args[1]], orig)]
    if op == "csrc":
        return [("csrrc", ["x0", args[0], args[1]], orig)]
    if op == "csrsi":
        return [("csrrsi", ["x0", args[0], args[1]], orig)]
    if op == "csrci":
        return [("csrrci", ["x0", args[0], args[1]], orig)]
    return [(op, args, orig)]


def assemble(src_path: Path, hex_path: Path, lst_path: Path, depth: int = 2048):
    lines = src_path.read_text(encoding="utf-8").splitlines()

    # Pass 1: collect labels, constants (.equ), and expanded instruction list
    consts = {}
    labels = {}
    items = []  # (pc, op, args, orig_text, line_no)
    pc = 0

    for lineno, raw in enumerate(lines, 1):
        # Strip comments (# or //)
        line = re.sub(r"(?://|#).*$", "", raw).strip()
        if not line:
            continue

        # Handle .equ NAME, VALUE
        if line.startswith(".equ "):
            m = re.match(r"^\.equ\s+([A-Za-z_][A-Za-z0-9_]*)\s*,\s*(.+)$", line)
            if not m:
                raise ValueError(f"Line {lineno}: invalid .equ syntax: {raw}")
            consts[m.group(1)] = parse_int(m.group(2))
            continue

        # Handle .org ADDR
        if line.startswith(".org "):
            target = parse_int(line[5:].strip())
            if target < pc or target % 4 != 0:
                raise ValueError(f"Line {lineno}: invalid .org 0x{target:x} (current pc=0x{pc:x})")
            while pc < target:
                items.append((pc, "addi", ["x0", "x0", "0"], ".org pad nop", lineno))
                pc += 4
            continue

        # Handle label(s) on the line
        while ":" in line:
            lbl, rest = line.split(":", 1)
            lbl = lbl.strip()
            if lbl in labels:
                raise ValueError(f"Line {lineno}: duplicate label '{lbl}'")
            labels[lbl] = pc
            line = rest.strip()

        if not line:
            continue

        parts = line.split(None, 1)
        op = parts[0].lower()
        arg_str = parts[1] if len(parts) > 1 else ""
        args = [a.strip() for a in arg_str.split(",") if a.strip()] if arg_str else []

        # Substitute .equ constants in arguments
        def sub_const(tok: str) -> str:
            if tok in consts:
                return hex(consts[tok])
            m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s*\(([^)]+)\)$", tok)
            if m and m.group(1) in consts:
                return f"{hex(consts[m.group(1)])}({m.group(2)})"
            return tok

        args = [sub_const(a) for a in args]

        for exp_op, exp_args, orig_txt in expand_pseudo(op, args, line):
            items.append((pc, exp_op, exp_args, orig_txt, lineno))
            pc += 4

    # Pass 2: encode every instruction
    R_OPS = {
        "add":  (0x00, 0x0), "sub":  (0x20, 0x0), "sll":  (0x00, 0x1),
        "slt":  (0x00, 0x2), "sltu": (0x00, 0x3), "xor":  (0x00, 0x4),
        "srl":  (0x00, 0x5), "sra":  (0x20, 0x5), "or":   (0x00, 0x6),
        "and":  (0x00, 0x7), "mul":  (0x01, 0x0),
    }
    I_ALU_OPS = {
        "addi": 0x0, "slti": 0x2, "sltiu": 0x3, "xori": 0x4, "ori": 0x6, "andi": 0x7,
    }
    I_SH_OPS = {
        "slli": (0x00, 0x1), "srli": (0x00, 0x5), "srai": (0x20, 0x5),
    }
    LOAD_OPS = {"lb": 0x0, "lh": 0x1, "lw": 0x2, "lbu": 0x4, "lhu": 0x5}
    STORE_OPS = {"sb": 0x0, "sh": 0x1, "sw": 0x2}
    BR_OPS = {"beq": 0x0, "bne": 0x1, "blt": 0x4, "bge": 0x5, "bltu": 0x6, "bgeu": 0x7}
    CSR_REG_OPS = {"csrrw": 0x1, "csrrs": 0x2, "csrrc": 0x3}
    CSR_IMM_OPS = {"csrrwi": 0x5, "csrrsi": 0x6, "csrrci": 0x7}

    words = []
    lst_lines = []
    addr_to_labels = {}
    for k, v in labels.items():
        addr_to_labels.setdefault(v, []).append(k)

    for cur_pc, op, args, orig_txt, lineno in items:
        if cur_pc in addr_to_labels:
            for lbl in addr_to_labels[cur_pc]:
                lst_lines.append(f"\n{cur_pc:08x} <{lbl}>:")

        try:
            if op in R_OPS:
                f7, f3 = R_OPS[op]
                w = enc_r(f7, parse_reg(args[2]), parse_reg(args[1]), f3, parse_reg(args[0]))
            elif op in I_ALU_OPS:
                w = enc_i(parse_int(args[2]), parse_reg(args[1]), I_ALU_OPS[op], parse_reg(args[0]), 0x13)
            elif op in I_SH_OPS:
                f7, f3 = I_SH_OPS[op]
                shamt = parse_int(args[2]) & 0x1F
                w = enc_r(f7, shamt, parse_reg(args[1]), f3, parse_reg(args[0]), 0x13)
            elif op in LOAD_OPS:
                imm, rs1 = parse_mem_op(args[1])
                w = enc_i(imm, rs1, LOAD_OPS[op], parse_reg(args[0]), 0x03)
            elif op in STORE_OPS:
                imm, rs1 = parse_mem_op(args[1])
                w = enc_s(imm, parse_reg(args[0]), rs1, STORE_OPS[op])
            elif op in BR_OPS:
                target = labels[args[2]] if args[2] in labels else cur_pc + parse_int(args[2])
                w = enc_b(target - cur_pc, parse_reg(args[1]), parse_reg(args[0]), BR_OPS[op])
            elif op == "lui":
                w = enc_u(parse_int(args[1]), parse_reg(args[0]), 0x37)
            elif op == "auipc":
                w = enc_u(parse_int(args[1]), parse_reg(args[0]), 0x17)
            elif op == "__la_hi":
                target = labels[args[1]]
                hi, _ = split_imm32(target)
                w = enc_u(hi, parse_reg(args[0]), 0x37)
            elif op == "__la_lo":
                target = labels[args[1]]
                _, lo = split_imm32(target)
                w = enc_i(lo, parse_reg(args[0]), 0x0, parse_reg(args[0]), 0x13)
            elif op == "jal":
                target = labels[args[1]] if args[1] in labels else cur_pc + parse_int(args[1])
                w = enc_j(target - cur_pc, parse_reg(args[0]))
            elif op == "jalr":
                imm, rs1 = parse_mem_op(args[1])
                w = enc_i(imm, rs1, 0x0, parse_reg(args[0]), 0x67)
            elif op in CSR_REG_OPS:
                w = enc_csr(parse_csr(args[1]), parse_reg(args[2]), CSR_REG_OPS[op], parse_reg(args[0]))
            elif op in CSR_IMM_OPS:
                uimm = parse_int(args[2])
                if not (0 <= uimm <= 31):
                    raise ValueError(f"CSR uimm {uimm} out of 0..31")
                w = enc_csr(parse_csr(args[1]), uimm, CSR_IMM_OPS[op], parse_reg(args[0]))
            elif op == "ecall":
                w = 0x00000073
            elif op == "ebreak":
                w = 0x00100073
            elif op == "mret":
                w = 0x30200073
            elif op == "wfi":
                w = 0x10500073
            else:
                raise ValueError(f"Unsupported opcode: {op}")
        except Exception as e:
            raise RuntimeError(f"Error at {src_path.name}:{lineno} ('{orig_txt}'): {e}") from e

        words.append(w)
        lst_lines.append(f"  {cur_pc:04x}:  {w:08x}    {orig_txt}")

    if len(words) > depth:
        raise ValueError(f"Program size {len(words)} words exceeds SRAM depth {depth} words")

    # Pad remaining SRAM words with NOP (0x00000013) up to depth for clean $readmemh
    hex_lines = [f"{w:08x}" for w in words] + ["00000013"] * (depth - len(words))
    hex_path.write_text("\n".join(hex_lines) + "\n", encoding="utf-8")
    lst_path.write_text("\n".join(lst_lines) + "\n", encoding="utf-8")

    print(f"[ASM_OK] {src_path.name} -> {hex_path.name} ({len(words)} instructions / {len(words)*4} bytes, padded to {depth} words)")
    print(f"[LABELS] " + ", ".join(f"{k}=0x{v:04x}" for k, v in labels.items()))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        print("Usage: python asm_rv32.py <input.S> <output.hex> <output.lst>")
        sys.exit(1)
    assemble(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]))
