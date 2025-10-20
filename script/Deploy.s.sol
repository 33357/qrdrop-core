// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {Airdrop} from "../src/Airdrop.sol";
import {Strings} from "lib/openzeppelin-contracts/contracts/utils/Strings.sol";

contract Deploy is Script {
    function run() external {
        vm.startBroadcast();
        address airdrop = address(new Airdrop());
        vm.stopBroadcast();
        writeToFile(address(airdrop), "Airdrop");
    }

    function writeToFile(address target, string memory name) internal {
        string[] memory inputs = new string[](9);
        inputs[0] = "yarn";
        inputs[1] = "--cwd";
        inputs[2] = "sdk";
        inputs[3] = "ts-node";
        inputs[4] = "src/config/deployment.ts";
        inputs[5] = Strings.toString(block.chainid);
        inputs[6] = name;
        inputs[7] = Strings.toHexString(uint256(uint160(target)), 20);
        inputs[8] = "";
        bytes memory output = vm.ffi(inputs);
        console.log(string(output));
    }
}
