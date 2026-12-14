// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title WETH — Wrapped Ether (Assignment 17)
/// @notice Wrapper contract: jitna ETH deposit karo, utna hi WETH mint hota
///         hai (1 ETH = 1 WETH). WETH burn karke utna hi ETH wapas milta
///         hai — poora balance bhi unwrap ho sakta hai aur hissa (partial)
///         bhi, masalan 2 WETH mein se 0.5 unwrap karna.
///
///         ETH native coin hai, ERC-20 nahi — is ke paas approve /
///         transferFrom / balanceOf nahi hain. WETH ETH ko ERC-20 ki shakal
///         deta hai taake DEX, lending aur stablecoin engine jaisay
///         contracts ETH ko baaki tokens ki tarah handle kar saken.
///
///         Bunyadi rule (invariant): totalSupply hamesha is contract mein
///         lock ETH ke barabar hoti hai. Har WETH ke peeche 1 ETH para hai,
///         is liye WETH ki price hamesha ETH ke barabar rehti hai.
contract WETH {
    string public constant name = "Wrapped Ether";
    string public constant symbol = "WETH";
    uint8 public constant decimals = 18;

    uint256 public totalSupply;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event Deposit(address indexed user, uint256 amount);
    event Withdrawal(address indexed user, uint256 amount);

    error ZeroAmount();
    error InsufficientBalance();
    error InsufficientAllowance();
    error TransferToZeroAddress();
    error EthTransferFailed();

    /// @notice ETH deposit karo, badle mein bilkul utna hi WETH mint hoga.
    ///         Masalan deposit() ke saath 2 ETH bhejo to 2 WETH milenge.
    function deposit() public payable {
        if (msg.value == 0) revert ZeroAmount();

        balanceOf[msg.sender] += msg.value;
        totalSupply += msg.value;

        emit Deposit(msg.sender, msg.value);
        emit Transfer(address(0), msg.sender, msg.value);
    }

    /// @notice Seedha ETH bhejna bhi wrap kar deta hai — wallet se contract
    ///         ko ETH transfer karo, WETH khud mint ho jayega.
    receive() external payable {
        deposit();
    }

    /// @notice WETH burn karke utna hi ETH wapas lo. Amount poora balance
    ///         bhi ho sakta hai aur us ka hissa bhi (partial unwrap).
    /// @param amount Kitna WETH unwrap karna hai (wei mein).
    function withdraw(uint256 amount) public {
        if (amount == 0) revert ZeroAmount();
        if (balanceOf[msg.sender] < amount) revert InsufficientBalance();

        // Pehle state badlo (burn), phir ETH bhejo. Is order ki wajah se
        // reentrancy attack kaam nahi karta: dobara withdraw() call ho bhi
        // jaye to balance pehle hi kam ho chuka hota hai.
        balanceOf[msg.sender] -= amount;
        totalSupply -= amount;

        emit Withdrawal(msg.sender, amount);
        emit Transfer(msg.sender, address(0), amount);

        (bool success,) = payable(msg.sender).call{value: amount}("");
        if (!success) revert EthTransferFailed();
    }

    /// @notice ERC-20 transfer: apna WETH kisi aur ko bhejo.
    function transfer(address to, uint256 amount) public returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    /// @notice ERC-20 approve: kisi contract (masalan DEX ya stablecoin
    ///         engine) ko ijazat do ke wo tumhara WETH transferFrom se
    ///         kheench sakay. Native ETH par ye mumkin nahi tha — yehi
    ///         WETH ka asal faida hai.
    function approve(address spender, uint256 amount) public returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    /// @notice ERC-20 transferFrom: approved spender tumhari taraf se WETH
    ///         move karta hai.
    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            if (allowed < amount) revert InsufficientAllowance();
            allowance[from][msg.sender] = allowed - amount;
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        if (to == address(0)) revert TransferToZeroAddress();
        if (balanceOf[from] < amount) revert InsufficientBalance();

        balanceOf[from] -= amount;
        balanceOf[to] += amount;

        emit Transfer(from, to, amount);
    }
}
