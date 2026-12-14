# 17 — WETH Wrapper (Foundry)

Assignment: Ek wrapper banao jo har deposit kiye gaye ETH ke badle
**1 WETH mint** kare. Balance ka **hissa (partial)** unwrap bhi ho sakay —
WETH burn ho aur utna hi ETH user ko wapas mil jaye.

## Analogy

ETH jeb mein para **cash** hai, aur DeFi ki machines cash nahi letin —
wo sirf ERC-20 **token chip** leti hain. Tum cash counter par jama karte
ho, utni hi value ki chip (WETH) mil jati hai. Chip wapas do, ca
sh wapas.
1 ETH = 1 WETH, hamesha, kyunke har WETH ke peeche contract mein 1 ETH
lock para hai.

## Files

```text
17-weth-wrapper/
├── foundry.toml
├── .env.example
├── src/
│   └── WETH.sol              (wrapper + poora ERC-20)
├── script/
│   ├── DeployWETH.s.sol      (Sepolia/local deploy)
│   └── WrapUnwrap.s.sol      (0.01 wrap + 0.004 partial unwrap demo)
└── test/
    └── WETH.t.sol            (9 tests, reentrancy attacker समेत)
```

Koi external dependency nahi hai (forge-std bhi nahi, OpenZeppelin bhi
nahi), is liye `forge install` ki zaroorat nahi — commands seedha
chalengi, GitHub download ka koi chakkar nahi.

## Code kaise kaam karta hai

- `deposit()` payable hai: jitna ETH `msg.value` mein aya, bilkul utna
  WETH `balanceOf[msg.sender]` mein mint ho jata hai aur `totalSupply`
  barh jati hai. `Deposit` aur `Transfer(0x0 → tum)` events nikalte hain.
- `receive()` ki wajah se contract ko seedha ETH bhejna bhi wrap kar
  deta hai.
- `withdraw(amount)` pehle WETH **burn** karta hai (balance aur supply
  kam), phir utna ETH `call` se wapas bhejta hai. Amount poora balance
  bhi ho sakta hai aur hissa bhi — yehi partial unwrap hai. Burn pehle
  karne ki wajah se reentrancy attack kaam nahi karta (test mein
  attacker contract se sabit bhi kiya hai).
- Baaki `transfer` / `approve` / `transferFrom` standard ERC-20 hain.
  Yehi wo cheez hai jo native ETH nahi kar sakta tha, aur yehi WETH ka
  asal faida hai — DEX ya stablecoin engine `approve` ke baad
  `transferFrom` se tumhara WETH kheench sakta hai.
- Bunyadi rule: \*\*`totalSupply` hamesha contract mein lock ETH ke
  barabar\*\* rehti hai. Isi liye WETH ki price hamesha ETH ke barabar hai.

## Test command (main chala kar check kar chuka hoon: 9/9 pass)

Folder ke andar ja kar:

```bash
forge test -vv
```

Expected output:

```text
[PASS] testDepositMintsOneToOne()
[PASS] testDirectEthTransferWraps()
[PASS] testErc20TransferApproveTransferFrom()
[PASS] testFullUnwrap()
[PASS] testMultipleUsersBackingInvariant()
[PASS] testPartialUnwrap()
[PASS] testReentrancyCannotDoubleWithdraw()
[PASS] testWithdrawMoreThanBalanceReverts()
[PASS] testZeroAmountsRevert()
Suite result: ok. 9 passed; 0 failed
```

Sab se zaroori do tests assignment ki demand sabit karte hain:
`testDepositMintsOneToOne` (2 ETH → 2 WETH) aur `testPartialUnwrap`
(2 WETH mein se 0.5 burn → 0.5 ETH wapas, 1.5 WETH baaki).

## Sepolia par deploy + wrap + partial unwrap

Ye folder `Solidity-Projects` ke andar rakho, phir Git Bash mein:

```bash
cd /e/Solidity-Projects-organized/Solidity-Projects/17-weth-wrapper
source ../.env
echo "RPC: $SEPOLIA_RPC_URL"
test -n "$PRIVATE_KEY" && echo "PRIVATE_KEY set hai" || echo "PRIVATE_KEY khaali hai!"
cast balance 0x6c8a72866C18c7B269bBf5CcDb817d34F483666F --rpc-url "$SEPOLIA_RPC_URL" --ether
```

Balance 0.02 ETH se zyada hona chahiye (0.01 wrap + gas). Phir deploy:

```bash
source ../.env
forge script script/DeployWETH.s.sol --rpc-url "$SEPOLIA_RPC_URL" --private-key "$PRIVATE_KEY" --broadcast
```

Output mein `weth: address 0x...` aayega. Wo address yahan lagao
(`=` ke baad space nahi):

```bash
export WETH_ADDRESS=0xYAHAN_DEPLOY_WALA_ADDRESS
echo $WETH_ADDRESS
```

**Step 1 — Wrap: 0.01 ETH deposit, 0.01 WETH mint**

```bash
source ../.env
cast send $WETH_ADDRESS "deposit()" --value 0.01ether --rpc-url "$SEPOLIA_RPC_URL" --private-key "$PRIVATE_KEY"
cast call $WETH_ADDRESS "balanceOf(address)(uint256)" 0x6c8a72866C18c7B269bBf5CcDb817d34F483666F --rpc-url "$SEPOLIA_RPC_URL"
```

Expected: `10000000000000000` (0.01 WETH wei mein). Transaction hash
note kar lo — ye wrap ka saboot hai.

**Step 2 — Partial unwrap: 0.004 WETH burn, 0.004 ETH wapas**

```bash
source ../.env
cast send $WETH_ADDRESS "withdraw(uint256)" 4000000000000000 --rpc-url "$SEPOLIA_RPC_URL" --private-key "$PRIVATE_KEY"
cast call $WETH_ADDRESS "balanceOf(address)(uint256)" 0x6c8a72866C18c7B269bBf5CcDb817d34F483666F --rpc-url "$SEPOLIA_RPC_URL"
cast call $WETH_ADDRESS "totalSupply()(uint256)" --rpc-url "$SEPOLIA_RPC_URL"
cast balance $WETH_ADDRESS --rpc-url "$SEPOLIA_RPC_URL"
```

Expected teeno jagah: `6000000000000000` (0.006) — tumhara WETH balance,
total supply, aur contract mein lock ETH, teeno barabar. Yehi partial
unwrap aur 1:1 backing ka on-chain saboot hai. Is transaction ka hash
bhi note kar lo.

**Route B (optional):** Upar walay do cast steps ki jagah ek script bhi
yehi kaam karti hai — 0.01 wrap, 0.004 unwrap:

```bash
source ../.env
export WETH_ADDRESS=0xYAHAN_DEPLOY_WALA_ADDRESS
forge script script/WrapUnwrap.s.sol --rpc-url "$SEPOLIA_RPC_URL" --private-key "$PRIVATE_KEY" --broadcast
```

Dono routes mein se **ek** chalana. Agar cast wala pehle kar liya aur
phir script bhi chala di, to balance 0.006 ki jagah 0.012 ho jayega —
ghalat nahi hai, bas hisaab badal jayega.

**MetaMask mein WETH dekhna ho to:** Import tokens → address
`$WETH_ADDRESS` wala, symbol `WETH`, decimals `18`.

## Agar ye folder alag GitHub repo banana hai

```bash
cp .env.example .env
notepad .env
```

`.env` mein apni `PRIVATE_KEY` aur RPC dalo (`=` ke baad space bilkul
nahi), phir upar wali commands mein `source ../.env` ki jagah
`source .env` use karo. `.env` kabhi GitHub par push mat karna —
`.gitignore` mein pehle se hai.

## Troubleshooting

- **`WETH_ADDRESS`&#32;khaali / cast error:** Har naye terminal mein
  `export WETH_ADDRESS=...` dobara karna parta hai. `echo $WETH_ADDRESS`
  se pehle check kar lo.
- **RPC connection timeout:** Code ka masla nahi, network ka hai. Agar
  deploy se pehle fail hua to koi transaction nahi gayi, command dobara
  chala do. Agar wrap/unwrap ke waqt timeout aaye to pehle
  `balanceOf` check karo — ho sakta hai transaction ja chuki ho, dobara
  bhejne se do dafa wrap ho jayega.
- **`InsufficientBalance`&#32;revert:** Unwrap amount tumhare WETH balance
  se zyada hai. Pehle `balanceOf` dekho, phir utna ya kam unwrap karo.

## Assignment demand checklist

- [x] Har ETH deposit par bilkul 1 WETH mint (`deposit`, 1:1)
- [x] Balance ka hissa unwrap: WETH burn, utna hi ETH wapas (`withdraw`)
- [x] Poora ERC-20: `transfer`, `approve`, `transferFrom`, events
- [x] Seedha ETH bhejne par auto-wrap (`receive`)
- [x] `forge test` chala kar verify kiya (9/9 pass)
- [x] Anvil par deploy + wrap 0.01 + partial unwrap 0.004 + script,
      teeno Cast se verify kiye (balance 0.006, supply = lock ETH)
- [x] Sepolia deploy + wrap + partial unwrap on-chain verify ho gaya
      (neeche record hai)

## Sepolia record (2026-12-14, on-chain verify kiya gaya)

- WETH contract: `0x65746946C2CF1691514f36E2F54BC8464185BAb0`
- Deploy tx: `0xe47fb89e973d6dc4307ecc1ba67e323cbe36e1b8ce606c176ce908bbab4182f6`
  (block 12336332)
- Wrap 0.01 ETH tx: `0x45b7132a4c44a0b3b827135860ee0e9e9d95adf455c9fb2f048e3178279e3965`
  (block 12336465) — balance 0.01 WETH, supply 0.01, lock ETH 0.01
- Partial unwrap 0.004 WETH tx:
  `0x2aaed07ca678a0eb8d4f25f090e1ec22dc091e2333776888e3e89d74e471dac0`
  (block 12336477) — balance 0.006 WETH, supply 0.006, lock ETH 0.006,
  0.004 ETH wallet mein wapas