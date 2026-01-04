require('dotenv').config();
const { Telegraf } = require('telegraf');
const { ethers } = require('ethers');

const bot = new Telegraf(process.env.BOT_TOKEN);

// Base RPC and wallet (your funded wallet)
const provider = new ethers.JsonRpcProvider('https://mainnet.base.org');
const wallet = new ethers.Wallet(process.env.PRIVATE_KEY, provider);

const CONTRACT_ADDRESS = process.env.CONTRACT_ADDRESS;
const ABI = require('./abi.json'); // You'll create this after deployment (from Remix)
const contract = new ethers.Contract(CONTRACT_ADDRESS, ABI, wallet);

bot.start((ctx) => {
    ctx.replyWithMarkdownV2(`
*🏙️🐒 Welcome to Ape City Launchpad \\- Base Chain*

Launch your memecoin for *FREE* \\(only gas\\)  
Bonding curve → Auto Uniswap V3 migration  
Creator gets 0\\.1 ETH reward on success  
Platform fair & rug\\-proof \\(burned LP\\)

Use /launch to create your token now!
    `);
});

bot.command('launch', (ctx) => {
    ctx.replyWithMarkdownV2(`
*Launch your token*

Reply with format:
`Name` | `Symbol` | `Supply`

Example:
`Doge King` | `DOGK` | `1000000000`
    `);
});

bot.on('text', async (ctx) => {
    const text = ctx.message.text.trim();
    if (!text.includes('|')) return;

    const parts = text.split('|').map(p => p.trim());
    if (parts.length !== 3) {
        return ctx.reply('❌ Wrong format. Use: Name | Symbol | Supply');
    }

    const [name, symbol, supplyStr] = parts;

    try {
        const supply = ethers.parseUnits(supplyStr, 18);

        ctx.reply('🚀 Launching your token... Please wait 15–40 seconds');

        const tx = await contract.launchToken(name, symbol, supply);
        const receipt = await tx.wait();

        ctx.replyWithMarkdownV2(`
✅ *Token Launched Successfully!*

Name: ${name}
Symbol: ${symbol}
Supply: ${supplyStr}

🔗 Token Address: \`${receipt.logs[0].address}\` \\(check Basescan\\)

Trading starts immediately via bonding curve\\.
When it reaches ~4\\.2 ETH bought → auto\\-migrates to Uniswap V3 with burned LP!

Share this bot and pump it 🏙️🐒
        `);
    } catch (error) {
        console.error(error);
        ctx.reply('❌ Launch failed. Check parameters or try again later.');
    }
});

bot.launch();
console.log('Ape City Bot is LIVE on Base!');
process.once('SIGINT', () => bot.stop('SIGINT'));
process.once('SIGTERM', () => bot.stop('SIGTERM'));
