//create deposit backup
//first check the current server to see if the private key is stored on
//the server.

let privKey = await fetch("/deposit.txt").then( result =>{ 
    return result.text();
}).catch( error =>{
    //console.log("Deposit Key Error: " + error);
    return false;
});

//if not stored on the current server we check the defualt server then		
if( ! privKey ){
    privKey 	= await fetch( this.#default_scriptbill_server + "/deposit.txt").then( result =>{ 
        return result.text();
    }).catch( error =>{
        //console.log("Deposit Key Error: " + error);
        return false;
    });
}

if( ! privKey ){
    this.errorMessage("Private Key not found, Exchange Market Deposit Can't Be Ignited!!!");
    //console.log("Private Key not found, Exchange Market Deposit Can't Be Ignited!!!");
    return false;
}

var id 				= await this.generateKey(10);
await this.setPrivateKey( privKey, id );

if( ! this.exchangeKey || this.exchangeKey != await this.getPublicKey(id) ){
    this.errorMessage("Exchange Key Found didn't Match...");
    //console.log("Exchange Key Found didn't Match...");
    return false;
}

//a security addition to protect unsolicited deposits.
if( ! this.depositInstance && ! this.depositInstanceKey ){
    this.errorMessage("Unsolicited deposits not allowed when depositing to the exchange market");
    //console.log("Unsolicited deposits not allowed when depositing to the exchange market");
    return false;
}

//if no note was withdrawing credit, the exchange market takes over.
let note = false;
this.#isExchangeDeposit = true;
    
if( this.#note )			
    note 		= JSON.parse( JSON.stringify( this.#note ) );

let exchangeNote 		= await this.getCurrentExchangeNote( creditType );
let noteBlock 			= await this.getTransBlock(1, {noteType: creditType});
//console.log( exchangeNote, typeof exchangeNote );
if( noteBlock && noteBlock.length && noteBlock[0].blockID && noteBlock[0].noteType  ) {
    
    if( ! exchangeNote || ! exchangeNote.exchangeID )
        exchangeNote 	=  await this.getCurrentExchangeNote( noteBlock[0].noteType );
    
    if( ! exchangeNote && noteBlock[0].exchangeNote && noteBlock[0].exchangeNote.exchangeID )
        exchangeNote 		= JSON.parse( JSON.stringify( noteBlock[0].exchangeNote ) );
}
    
if( exchangeNote && exchangeNote.exchangeID ) {
    //console.log( "exchange note " + JSON.stringify( exchangeNote ) );
    //await this.createAlert("cheeck Exchange");
    
    this.#currentNote 				= JSON.parse( JSON.stringify( exchangeNote ) );
    this.#currentNote.noteAddress 	= exchangeNote.exchangeID;
    this.#currentNote.noteSecret 	= exchangeNote.exchangeKey;
    this.#isExchangeMarketMining 	= true;
    
    if( ! this.#currentNote.walletID ){
        if( this.#fiatCurrencies[testType] ){
            var string 		= "SCRIPTBANKFIATEXCHANGEWALLET";
            this.#currentNote.walletID 	= await this.hashed( string );
        } else {
            this.#currentNote.walletID 	= await this.generateKey(30);
        }
    }
    
    if( this.#currentNote.noteType != creditType )
        this.#currentNote.noteType = creditType;
    
    if( ! this.#currentNote.demandValue )
        this.#currentNote.demandValue = 0;
    
    //this.#currentNote.demandValue 	+= parseFloat( amount );
    // let noteValue 					= this.#note.noteValue;
    // this.#note.noteValue 			= this.#note.demandValue;
    this.#currentNote.withdrawAccount = {
        accountType		: 'BTC',
        accountDetails	: await this.getScriptbankAccounts()
    };
    
    //
    //this.realB 						= await this.withdrawCredit( amount );

    //this.#note.noteValue 			= noteValue;
    //this.#currentNote 				= JSON.parse( JSON.stringify( this.#note ) );
    //this.#note 						= JSON.parse( JSON.stringify(  note ) );
    
    //console.log( "withdrawal block " + JSON.stringify( this.realB  ) );
    //await this.createAlert("cheeck Withdrawal");
    
    if( this.#currentNote.withdrawAccount ){
        this.withdrawAccount 				= JSON.parse( JSON.stringify( this.#currentNote.withdrawAccount ) );
        console.log("Running Deposits...");
        this.s.checkInNote 		= JSON.stringify(this.#currentNote);
        return await this.#createDeposit( amount, creditType );
    } else {
        this.errorMessage("Not Running Deposits...", this.realB);
        return false;
    }
} else {
    this.errorMessage("No Exchange Note Found to Handle this Request!");
    //console.log("No Exchange Note Found to Handle this Request!");
    return false;
}