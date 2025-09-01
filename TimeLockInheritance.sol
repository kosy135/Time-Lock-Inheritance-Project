// SPDX-License-Identifier: MIT

pragma solidity ^0.8.26;

contract TimeLockedInheritance{
    enum State {Active, Executed, Canceled}

    address public immutable owner;
    address public guardian;

    struct Heir { 
        uint16 bps; 
        bool exists;
        }

        mapping (address => Heir) public heirs;
        address[] public heirList;
        uint256 public totalBps;

    uint256 public unlockTime;
    uint256 public inactivityPeriod;
    uint256 public lastHeartBeat;
    bool public inactiveDeclared;

    State public state;
    uint256 public executionBalance;
    mapping (address => uint256) public claimed;

    uint256 private guard = 1;
    modifier nonReentrant(){
        require(guard == 1, "REENTRANCY");
        guard = 2; _; guard = 1;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "NOT OWNER"); _;
    }
    modifier onlyGuardian(){
        require(msg.sender == guardian, "NOT GUARDIAN"); _;
    }

    event HeirAdded(address indexed who, uint16 bps);
    event HeirUpdated(address indexed who, uint16 bps);
    event HeirRemoved (address indexed who);
    event UnlockTimeUpdated(uint256 when);
    event inactivityParamsUpdated(uint256 periodSeconds, address guardian);
    event Heartbeat (address indexed by, uint256 at);
    event InactivityDeclared(address indexed by, uint256 at);
    event Executed(uint256 balanceSnap, string reason);
    event Claimed(address indexed who, uint256 amount);
    event Canceled(string reason);

    constructor(
        uint256 _unlockTime,
        uint256 _inactivityPeriod,
        address _guardian
      ) payable {
        require(_guardian != address(0), "INVALID GUARDIAN");
        owner = msg.sender;
        unlockTime = _unlockTime;
        inactivityPeriod = _inactivityPeriod;
        guardian = _guardian;
        lastHeartBeat = block.timestamp;
        state = State.Active;
    }

    receive() external payable {}
        function deposit() external payable {}

    function addOrUpdateHeir(address who, uint16 bps) external onlyOwner {
            require(state == State.Active, "LOCKED");
            require(who != address(0), "ZERO_ADDR");
            require(bps > 0, "INVALID_BPS");
            
            if (heirs[who].exists){
                totalBps = (totalBps - heirs[who].bps) + bps;
                heirs[who].bps = bps;
                emit HeirUpdated(who, bps);
            } else {
                heirs[who] = Heir({bps: bps, exists: true});
                heirList.push(who);
                totalBps += bps;
                emit HeirAdded(who, bps);
            }   
            }
    function removeHeir (address who) external onlyOwner {
         require(state == State.Active, "LOCKED");
         require(heirs[who].exists, "NO HEIR");
         totalBps -= heirs[who].bps;
         delete heirs[who];

         for (uint256 i = 0; i < heirList.length; i++) {
            if (heirList[i] == who ){
                heirList[i] = heirList[heirList.length - 1];
                heirList.pop();
                break;
            }
         }

         emit HeirRemoved(who);
    } 

    function setUnlockTime(uint256 when) external onlyOwner {
        require(state == State.Active, "LOCKED");
        unlockTime = when; 
        emit UnlockTimeUpdated(when);
    }
    
      function setInactivityParams(uint256 periodSeconds, address newGuardian) external onlyOwner {
        require(state == State.Active, "LOCKED");
        require(newGuardian != address(0), "ZERO_GUARDIAN");
        inactivityPeriod = periodSeconds;
        guardian = newGuardian; 
        emit inactivityParamsUpdated(periodSeconds, newGuardian);
    }
      
    function heartbeat() external onlyOwner{
        lastHeartBeat = block.timestamp;
        emit Heartbeat(msg.sender, lastHeartBeat);
        inactiveDeclared = false;
    }

    function declareInactive() external onlyGuardian {
        require(state == State.Active, "LOCKED");
        require(block.timestamp >= lastHeartBeat + inactivityPeriod, "NOT ACTIVE");
        inactiveDeclared = true;
        emit InactivityDeclared(msg.sender, block.timestamp);
    }

    function execute() external {
        require(state == State.Active, "ALREADY DONE");
        require(totalBps == 10000, "BPS! = 100%");

        bool timeOk = block.timestamp >= unlockTime;
        bool inactivityOk = inactiveDeclared;
        require(timeOk || inactivityOk, "NOT ELIGIBLE");

        state = State.Executed;
        executionBalance = address(this).balance;
        string memory reason = timeOk && inactivityOk ? "time+inactive": timeOk ? "time" : "inactive";
        emit Executed(executionBalance, reason);
    }
    function claim() external nonReentrant{
    require(state == State.Executed, "NOT EXECUTED");
    Heir memory h = heirs[msg.sender];
    require(h.exists, "NOT HEIR");
    uint256 entitled = (executionBalance * h.bps)/10000;
    uint256 due = entitled - claimed[msg.sender];
    require(due > 0, "NOTHING DUE");
    claimed[msg.sender] += due;
    (bool ok,) =
    payable(msg.sender).call{value: due} ("");
    require(ok, "TRANSFER FAIL");
    emit Claimed(msg.sender, due);
    }

    function cancel(string calldata reason) external onlyOwner {
        require (state == State.Active, "LOCKED"); 
        state = State.Canceled;
        emit Canceled(reason);
    }

    function ownerWithdraw (uint256 amount) external onlyOwner nonReentrant{
        require(state == State.Active || state == State.Canceled, "FROZEN");
        (bool ok,) = payable(owner).call{value: amount} ("");
        require(ok, "Withdraw Fail");
    }

    function heirCount() external view returns (uint256) {
        return heirList.length;}
}