# 多功能空投合约

这是一个支持多个空投活动的智能合约，允许用户创建自己的空投并使用默克尔树验证进行高效分发。

## 功能特性

- **多空投支持**：单个合约可管理多个独立的空投活动
- **灵活的代币支持**：支持 ETH 和任意 ERC20 代币
- **默克尔树验证**：使用默克尔树存储空投白名单，链上只需存储根哈希
- **时间限制**：每个空投都有截止时间
- **防重复领取**：每个地址在每个空投中只能领取一次
- **独立管理**：每个空投由其创建者独立管理

### 部署

```shell
source .env
forge script script/Deploy.s.sol:Deploy --rpc-url $ETH_HTTP_URL --private-key $PRIVATE_KEY --broadcast --with-gas-price 200000000
forge script script/Deploy.s.sol:Deploy --rpc-url $BSC_HTTP_URL --private-key $PRIVATE_KEY --broadcast
 --evm-version paris

forge verify-contract --etherscan-api-key $ETH_SCAN_APIKEY --rpc-url $ETH_HTTP_URL 0xA6C3Cb1465730b0aa2A0D9B6e210F8Dab5AC448D src/Airdrop.sol:Airdrop

forge verify-contract --etherscan-api-key $BSC_SCAN_APIKEY --rpc-url $BSC_HTTP_URL  0x47d1d2904b493606c4dd6b631ad385cd2877a83c src/Airdrop.sol:Airdrop