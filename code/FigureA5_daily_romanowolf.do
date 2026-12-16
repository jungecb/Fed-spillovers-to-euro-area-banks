**** LP spillover 	*****
**** Alexander Jung *****
**** December 15, 2026 *****


*ssc install newey2

clear
capture graph drop _all
cap drop all

* choose directory here
global root "J:/spillover"

****************************************************
* 1. LOAD DATA
****************************************************
use "$root\vardailyfactors3.dta", clear
merge 1:1 date using "$root\vardailydataset_082023.dta"
drop _merge

****************************************************
* 2. PREPARE GJ DATA (clean + collapse correctly)
****************************************************
* Replication data with shocks from Jaro 2024 and JK 2025
*--- First, prepare the using dataset ---
preserve
use "$root\GJ_LPreplication_daily.dta", clear

gen date = time
format date %td
keep if date >= td(01jan1999) 

* Correct collapse
ds date lsap, not
collapse (mean) `r(varlist)' (sum) lsap, by(date)

rename lsap lsap_gj

tempfile gjdata
save `gjdata'
restore


*--- Now merge with your current dataset ---
* Ensure your master date variable is Stata date
* (if already %td, this step is safe anyway)
format date %td

* Restrict master to same period if needed
*keep if date >= td(01jan1999)
merge m:1 date using `gjdata'
tab _merge
drop _merge



******************************
* IRF horizon
******************************

local hmax = 15
local hpre = 5

****************************************************
* WILD BOOTSTRAP SETTINGS
****************************************************
local breps = 2000
local bseed = 12345
local block = `hmax'

****************************************************
* ZLB DUMMY
****************************************************

gen ZLB = 0
replace ZLB = 1 if inrange(date, td(16dec2008), td(16dec2015))

****************************************************
* Normalise ECB monetary policy surprise
****************************************************
*gen ecb=ois_1m/100
gen ecb=ois_2y/100


****************************************************
* 3. TIME SERIES SETUP 
****************************************************

****************************************************
* FLAG EXCLUDED FOMC EVENTS — RETAIN TRADING DATES
****************************************************
gen byte excluded_event = 0

* ECB–Fed announcement overlaps
replace excluded_event = 1 if inlist(date, ///
    td(08oct2008), td(25nov2008), td(04nov2009), td(03nov2010), ///
    td(02nov2011), td(01aug2012), td(01may2013), td(31jul2013))

* European crisis developments
replace excluded_event = 1 if inlist(date, ///
    td(28apr2010), td(09aug2011))

* Remove inherited GJ time variable
capture drop time

* Build sequential trading-day index
sort date

capture drop time_td
gen time_td = _n

tsset time_td


****************************************************
* 4. FILL SHOCKS WITH ZERO 
****************************************************

foreach cc in cmp ofg lsap_gj dfg {
    replace `cc' = 0 if missing(`cc')
}



****************************************************
* 6. DEFINE RETURNS + LP VARIABLES (CLEAN)
****************************************************


*--------------------------------------------------*
* 2. HFI transformations (EVENT WINDOWS)
*--------------------------------------------------*

gen bankstocks = bankstoxx_level 
gen stocks = stoxx50_level

*-------------------------------*
* A. Stocks: PRE-EVENT PLACEBOS
*-------------------------------*

foreach var of varlist ///
    bankstocks stocks ///
    bankstocks_de bankstocks_fr ///
    bankstocks_it bankstocks_es {

    forvalues j = 1/`hpre' {
    local back = `j' + 1

    gen `var'pre`j' = ///
        100*(log(L1.`var') - log(L`back'.`var'))

    label variable `var'pre`j' ///
        "`var', cumulative pre-event window of `j' trading days"
	}
}

*-------------------------------
* B. Bond yields: PRE-EVENT PLACEBOS
*-------------------------------
foreach var of varlist ///
    bankbondyields bankbondyields_sen bankbondyields_sub ///
    bankbonds_de bankbonds_fr bankbonds_it bankbonds_es ///
    fed2yr fed5yr fed10yr ///
    ea2yr ea5yr ea10yr ///
    NFCbondyields {
    forvalues j = 1/`hpre' {
        local back = `j' + 1
        gen `var'pre`j' = 100*(L1.`var' - L`back'.`var')
        label variable `var'pre`j' ///
            "`var' (bp), cumulative pre-event window of `j' trading days"
    }
}


****************************************************
* PLACEBO CONTROLS: dated before the start of each pre-event window
* window j covers t-j-1 ... t-1; controls at t-j-2 and t-j-3
****************************************************
forvalues j = 1/`hpre' {
    local a = `j' + 2
    local c = `j' + 3
    foreach v in bankbondyields bankstocks edf_ea macrofci {
        gen PL1_`v'_`j' = L`a'.`v'
        gen PL2_`v'_`j' = L`c'.`v'
    }
    gen PL1_ADS_`j'    = L`a'.ADS
    gen PL2_ADS_`j'    = L`c'.ADS
    gen PL1_usdeur_`j' = L`a'.usdeur
    gen PL2_usdeur_`j' = L`c'.usdeur
}

****************************************************
* FED YIELD IMPACT VARIABLES
* Needed only for shock sign normalization
****************************************************

gen fed2yr0  = 100*(fed2yr - L.fed2yr)
gen fed10yr0 = 100*(fed10yr - L.fed10yr)


*-------------------------------*
* C. Credit risk: PRE-EVENT PLACEBOS
*-------------------------------*

foreach var of varlist edf_ea {

    forvalues j = 1/`hpre' {
    local back = `j' + 1

    gen `var'pre`j' = ///
        100*(L1.`var' - L`back'.`var')

    label variable `var'pre`j' ///
        "`var' (pp), cumulative pre-event window of `j' trading days"
	}
}

*-------------------------------*
* D. Macro FCI: PRE-EVENT PLACEBOS
*-------------------------------*

foreach var of varlist macrofci {

    forvalues j = 1/`hpre' {
    local back = `j' + 1

    gen `var'pre`j' = ///
        L1.`var' - L`back'.`var'

    label variable `var'pre`j' ///
        "`var', cumulative pre-event window of `j' trading days"
	}
}
****************************************************
* CHECK PLACEBO VARIABLES
****************************************************

forvalues j = 1/`hpre' {

    quietly count if !missing(bankbondyieldspre`j')
    di "bankbondyieldspre`j' nonmissing = " r(N)

    quietly count if !missing(bankstockspre`j')
    di "bankstockspre`j' nonmissing = " r(N)
}



label variable cmp "CMP"
label variable ofg "Odyssean FG"
label variable lsap_gj "LSAP"
label variable dfg "Delphic FG"


****************************************************
* PLACEBO ESTIMATION SAMPLE — MATCH DAILY BASELINE
****************************************************
gen byte post = ///
    inrange(date, td(01oct2008), td(31jan2020)) ///
    & excluded_event==0

assert post==0 if excluded_event==1

count if post==1
di "Daily observations eligible for placebo estimation = " r(N)

count if post==1 & FOMC==1
di "Included FOMC dates in placebo sample = " r(N)

****************************************************
* SHOCK SIGN NORMALIZATION
*
* Positive shock = monetary easing
* RAW SHOCKS (NO STANDARDISATION)
****************************************************

tempname b

* CMP, OFG, DFG -> Fed 2Y

foreach s in cmp ofg dfg {

    quietly regress fed2yr0 `s' ///
        if post==1 & FOMC==1, ///
        vce(robust)

    scalar `b' = _b[`s']

    di "`s' impact on Fed2yr = " scalar(`b')

    if scalar(`b') > 0 {
        gen `s'_ease = -`s'
        di "`s' flipped"
    }
    else {
        gen `s'_ease = `s'
        di "`s' unchanged"
    }
}

* LSAP -> Fed10Y

quietly regress fed10yr0 lsap_gj ///
    if post==1 & FOMC==1, ///
    vce(robust)

scalar `b' = _b[lsap_gj]

di "lsap_gj impact on Fed10yr = " scalar(`b')

if scalar(`b') > 0 {
    gen lsap_gj_ease = -lsap_gj
    di "lsap_gj flipped"
}
else {
    gen lsap_gj_ease = lsap_gj
    di "lsap_gj unchanged"
}

reg fed2yr0 cmp_ease if post==1 & FOMC==1
di "CMP beta = " _b[cmp_ease]

reg fed2yr0 ofg_ease if post==1 & FOMC==1
di "OFG beta = " _b[ofg_ease]

reg fed10yr0 lsap_gj_ease if post==1 & FOMC==1
di "LSAP beta = " _b[lsap_gj_ease]

reg fed2yr0 dfg_ease if post==1 & FOMC==1
di "DFG beta = " _b[dfg_ease]

****************************************************
* VERIFY DAILY SHOCK EVENT COVERAGE
****************************************************
count if post==1 & FOMC!=1 & ///
    (cmp_ease!=0 | ofg_ease!=0 | ///
     lsap_gj_ease!=0 | dfg_ease!=0)

di "Non-zero shock days outside FOMC dates = " r(N)

list date cmp_ease ofg_ease lsap_gj_ease dfg_ease ///
    if post==1 & FOMC!=1 & ///
    (cmp_ease!=0 | ofg_ease!=0 | ///
     lsap_gj_ease!=0 | dfg_ease!=0), noobs

****************************************************
* 2. CREATE LAG VARIABLES
****************************************************

* shock lags
foreach v in cmp_ease ofg_ease lsap_gj_ease dfg_ease {
    gen L1_`v' = L1.`v'
    gen L2_`v' = L2.`v'
}

* macro controls
gen L1_ADS    = L1.ADS
gen L2_ADS    = L2.ADS
gen L1_usdeur = L1.usdeur
gen L2_usdeur = L2.usdeur

* dependent-variable lags
foreach v in bankbondyields bankstocks edf_ea macrofci {
    gen L1_`v' = L1.`v'
    gen L2_`v' = L2.`v'
}


****************************************************
* SAVE PREPARED DATA FOR PLACEBO RW SECTION
****************************************************
sort time_td
capture drop block_id
gen block_id = floor((time_td + `block' - 1)/`block')

****************************************************
* SAVE PERMANENT PREPARED PLACEBO DATA
****************************************************
save "$root\placebo_daily_prepared.dta", replace



****************************************************
* PLACEBO DEPENDENT VARIABLES, TITLES AND UNITS
****************************************************
use "$root\placebo_daily_prepared.dta", clear
sort time_td

****************************************************
* REDEFINE REGRESSOR LISTS
* Local macros are not stored in the .dta file
****************************************************
local base ///
    cmp_ease ///
    ofg_ease ///
    lsap_gj_ease ///
    dfg_ease

local lags ///
    L1_cmp_ease L2_cmp_ease ///
    L1_ofg_ease L2_ofg_ease ///
    L1_lsap_gj_ease L2_lsap_gj_ease ///
    L1_dfg_ease L2_dfg_ease

local macro ///
    L1_ADS L2_ADS ///
    L1_usdeur L2_usdeur

local control

local depvars bankbondyields bankstocks edf_ea macrofci
local titles  `" "Bank bond yields" "Bank stocks" "Credit risk" "Macro FCI" "'
local units   `" "Basis points" "Percent" "Percentage points" "Index points" "'

local K : word count `depvars'
local S = 4
local H1 = `hpre'                  // five horizons: -1,...,-5
local NR = `K'*`H1'                // 4 outcomes x 5 horizons = 20
local rwreps = 2000
set seed `bseed'

****************************************************
* MATA: COLLECT INFLUENCE TERMS
****************************************************
mata:
mata clear

void rw_collect(string scalar yvar, string scalar xvars, string scalar touse,
                string scalar uvar, string scalar bvar,
                real scalar G, real scalar nshock)
{
    external real matrix D, BH
    real matrix X, Q, C, g
    real colvector y, u, bid, b
    real scalar i

    y   = st_data(., yvar, touse)
    X   = st_data(., tokens(xvars), touse)
    X   = X, J(rows(X),1,1)
    u   = st_data(., uvar, touse)
    bid = st_data(., bvar, touse)

    Q = invsym(cross(X,X))
    b = Q*cross(X,y)

    /*
      Influence terms for the first four coefficients.
      This requires the four shocks to be first in xvars.
    */
    C = (X*Q[.,1..nshock]):*u

    g = J(G,nshock,0)
    for (i=1; i<=rows(C); i++) {
        g[bid[i],.] = g[bid[i],.] + C[i,.]
    }

    D  = D, g
    BH = BH, b[1..nshock]'
}

real rowvector rw_p(real rowvector t, real matrix Ts)
{
    real colvector ord, maxt
    real rowvector padj
    real scalar J, R, k, pk, prev

    J = cols(t)
    R = rows(Ts)
    ord  = order(t',-1)
    padj = J(1,J,.)
    prev = 0

    for (k=1; k<=J; k++) {
        maxt = rowmax(Ts[.,ord[|k\J|]'])
        pk   = (1 + sum(maxt:>=t[ord[k]]))/(R+1)
        prev = max((prev,pk))
        padj[ord[k]] = prev
    }

    return(padj)
}

real scalar maxt_cv(real matrix Ts, real scalar level)
{
    real colvector m
    m = sort(rowmax(Ts),1)
    return(m[ceil(level*rows(m))])
}
end

****************************************************
* ESTIMATE ALL 20 PLACEBO LPs
* 4 outcomes x 5 pre-event horizons
****************************************************
use "$root\placebo_daily_prepared.dta", clear
sort time_td

capture drop bid
egen bid = group(block_id) if post==1
quietly summarize bid
local G = r(max)
global G_clusters = `G'

di "Number of 15-trading-day blocks = `G'"

mata: D = J(`G',0,.); BH = J(1,0,.); SENW = J(1,0,.); NOBS = J(1,0,.)

foreach y of local depvars {
    forvalues j = 1/`hpre' {
        local yh `y'pre`j'
        /*
          Shocks first (rw_collect uses columns 1-4).
          Controls dated t-j-2 and t-j-3, i.e. before the window.
        */
        local xvars `base' PL1_`y'_`j' PL2_`y'_`j' ///
              PL1_ADS_`j' PL2_ADS_`j' PL1_usdeur_`j' PL2_usdeur_`j'
        capture drop _touse _uhat
        gen byte _touse = post==1
        markout _touse `yh' `xvars' bid

        * Newey-West SEs retained for comparison
        capture quietly newey2 `yh' `xvars' if _touse, lag(5) force
        if _rc {
            di as error "newey2 failed for `y', placebo horizon -`j'"
            exit _rc
        }

        matrix nw = ( ///
            _se[cmp_ease], ///
            _se[ofg_ease], ///
            _se[lsap_gj_ease], ///
            _se[dfg_ease] ///
        )
        mata: SENW = SENW, st_matrix("nw")

        * OLS point estimates and residuals for joint block bootstrap
        capture quietly regress `yh' `xvars' if _touse
        if _rc {
            di as error "OLS failed for `y', placebo horizon -`j'"
            exit _rc
        }

        mata: NOBS = NOBS, J(1,`S',st_numscalar("e(N)"))

        predict double _uhat if _touse, resid

        mata: rw_collect( ///
            "`yh'", ///
            "`xvars'", ///
            "_touse", ///
            "_uhat", ///
            "bid", ///
            `G', ///
            `S' ///
        )

        di "Collected `y', placebo horizon -`j', N = " e(N)
    }
}

****************************************************
* JOINT BLOCK WILD BOOTSTRAP + ROMANO-WOLF
*
* Column order:
* outcome k (outer), placebo index j=1,...,5,
* shock s=1,...,4 (inner)
****************************************************
mata:
R  = strtoreal(st_local("rwreps"))
S  = strtoreal(st_local("S"))
K  = strtoreal(st_local("K"))
H1 = strtoreal(st_local("H1"))
G  = rows(D)

rseed(strtoreal(st_local("bseed")))

/*
  One Rademacher weight for each replication and block.
  The same W is used for every outcome, placebo horizon and shock.
*/
W  = 2*(runiform(R,G):>=0.5):-1
Ds = W*D

SEB  = sqrt(colsum(Ds:^2)/R)
T    = abs(Ds):/SEB
TOBS = abs(BH):/SEB

/*
  Main family, separately for each shock:
  4 outcomes x 5 placebo horizons = 20 responses.
*/
CV  = J(1,cols(BH),.)
PRW = J(1,cols(BH),.)

for (s=1; s<=S; s++) {
    idx = s :+ S:*(0..(K*H1-1))

    CV[idx]  = J(1,K*H1,maxt_cv(T[.,idx],0.95))
    PRW[idx] = rw_p(TOBS[idx],T[.,idx])

    printf(
        "shock %f: max-t critical value over %f placebo responses = %6.3f\n",
        s, K*H1, CV[idx[1]]
    )
}

/*
  Within-one-IRF critical value over five placebo horizons.
  Saved for information only.
*/
CVI = J(1,cols(BH),.)

for (s=1; s<=S; s++) {
    for (k=1; k<=K; k++) {
        idk = s :+ S:*(((k-1)*H1):+(0..(H1-1)))
        CVI[idk] = J(1,H1,maxt_cv(T[.,idk],0.95))
    }
}

/*
  Output rows are outcome x placebo horizon.
  h is stored as -1,-2,...,-5.
*/
M = J(K*H1,2+7*S,.)
r = 0

for (k=1; k<=K; k++) {
    for (jj=1; jj<=H1; jj++) {

        r++
        M[r,1] = k
        M[r,2] = -jj

        for (s=1; s<=S; s++) {
            col = ((k-1)*H1 + (jj-1))*S + s

            M[r,(2+(s-1)*7+1)..(2+s*7)] = (
                BH[col],
                SENW[col],
                SEB[col],
                CV[col],
                CVI[col],
                PRW[col],
                NOBS[col]
            )
        }
    }
}

st_matrix("RES_PLACEBO",M)
end

****************************************************
* CONVERT MATA RESULTS TO STATA DATA
****************************************************
local cn k h
foreach v in cmp ofg lsap dfg {
    local cn `cn' ///
        b_`v' ///
        se_`v' ///
        seboot_`v' ///
        cv_`v' ///
        cvirf_`v' ///
        prw_`v' ///
        nobs_`v'
}

matrix colnames RES_PLACEBO = `cn'

clear
svmat RES_PLACEBO, names(col)
sort k h

****************************************************
* POINTWISE AND SIMULTANEOUS BANDS
****************************************************
scalar z68 = invnormal(0.84)
scalar z95 = invnormal(0.975)

foreach v in cmp ofg lsap dfg {

    * Pointwise intervals
    gen ub68_`v' = b_`v' + z68*seboot_`v'
    gen lb68_`v' = b_`v' - z68*seboot_`v'

    gen ub95_`v' = b_`v' + z95*seboot_`v'
    gen lb95_`v' = b_`v' - z95*seboot_`v'

    /*
      95% max-t/sup-t band:
      family = 4 outcomes x 5 placebo horizons per shock.
    */
    gen ubrw_`v' = b_`v' + cv_`v'*seboot_`v'
    gen lbrw_`v' = b_`v' - cv_`v'*seboot_`v'

    gen ratio_`v' = seboot_`v'/se_`v'
}

summarize ratio_*

export delimited k h b_* prw_* using ///
    "$root\RW_pvalues_daily_placebo.csv", replace

	
****************************************************
* WESTFALL-YOUNG: PERMUTE SHOCK VECTORS ACROSS FOMC EVENTS
****************************************************
preserve
use "$root\placebo_daily_prepared.dta", clear
sort time_td
local permreps = 1999

capture drop ev
gen byte ev = post==1 & FOMC==1 & ///
    (cmp_ease!=0 | ofg_ease!=0 | lsap_gj_ease!=0 | dfg_ease!=0)
assert ev==0 if excluded_event==1
count if ev==1
di "Included FOMC events used for permutation = " r(N)
assert r(N) > 1

mata:
mata clear
real rowvector lp_pl(real matrix sh, real matrix Y,
                     pointer(real matrix) rowvector PC, real colvector post)
{
    real scalar c, n
    real matrix X, XX
    real colvector y, ok
    real rowvector B
    n = rows(sh); B = J(1, cols(Y)*4, .)
    for (c = 1; c <= cols(Y); c++) {
        X = sh, *(PC[c]), J(n, 1, 1)
        y  = Y[., c]
        ok = selectindex(post :& (rowmissing((y, X)) :== 0))
        XX = X[ok, .]
        B[|(c-1)*4+1 \ c*4|] = (invsym(cross(XX, XX)) * cross(XX, y[ok]))[1..4]'
    }
    return(B)
}
real rowvector rw_p(real rowvector t, real matrix Ts)
{
    real colvector ord, maxt
    real rowvector padj
    real scalar J, R, k, pk, prev
    J = cols(t); R = rows(Ts)
    ord = order(t', -1); padj = J(1, J, .); prev = 0
    for (k = 1; k <= J; k++) {
        maxt = rowmax(Ts[., ord[|k \ J|]'])
        pk   = (1 + sum(maxt :>= t[ord[k]])) / (R + 1)
        prev = max((prev, pk)); padj[ord[k]] = prev
    }
    return(padj)
}

dv   = tokens(st_local("depvars"))
Hp   = strtoreal(st_local("hpre"))
K    = cols(dv)
sh   = st_data(., "cmp_ease ofg_ease lsap_gj_ease dfg_ease")
post = st_data(., "post")
evix = selectindex(st_data(., "ev"))
R    = strtoreal(st_local("permreps"))

// regressions ordered: outcome k (outer), window j (inner) -> matches RW block
Y  = J(rows(sh), K*Hp, .)
PC = J(1, K*Hp, NULL)
c  = 0
for (k = 1; k <= K; k++) {
    for (j = 1; j <= Hp; j++) {
        c++
        js = strofreal(j)
        Y[., c] = st_data(., dv[k] + "pre" + js)
        PC[c] = &(st_data(., ("PL1_" + dv[k] + "_" + js, "PL2_" + dv[k] + "_" + js,
                              "PL1_ADS_" + js, "PL2_ADS_" + js,
                              "PL1_usdeur_" + js, "PL2_usdeur_" + js)))
    }
}

B0 = lp_pl(sh, Y, PC, post)
BP = J(R, cols(B0), .)
rseed(12345)
for (r = 1; r <= R; r++) {
    shp = sh
    shp[evix, .] = sh[evix[jumble(1::rows(evix))], .]   // permute event vectors jointly
    BP[r, .] = lp_pl(shp, Y, PC, post)
    if (mod(r, 200) == 0) printf("perm %f\n", r)
}

sdp  = sqrt(diagonal(variance(BP)))'
TP   = abs(BP) :/ sdp
TOBS = abs(B0) :/ sdp
PUN  = J(1, cols(B0), .)
for (jj = 1; jj <= cols(B0); jj++) PUN[jj] = (1 + sum(TP[., jj] :>= TOBS[jj])) / (R + 1)

// joint family: 4 shocks x 4 outcomes x 5 windows (80 hypotheses)
PWY_prim = rw_p(TOBS, TP)
// per shock: 4 outcomes x 5 windows (20 hypotheses), same family as RW
PWY_all = J(1, cols(B0), .)
for (s = 1; s <= 4; s++) {
    idx = s :+ 4 :* (0..(K*Hp-1))
    PWY_all[idx] = rw_p(TOBS[idx], TP[., idx])
}

OUT = J(cols(B0), 7, .)
for (jj = 1; jj <= cols(B0); jj++) {
    s = mod(jj-1, 4) + 1; kh = floor((jj-1)/4)
    OUT[jj, .] = (floor(kh/Hp) + 1, -(mod(kh, Hp) + 1), s, B0[jj], PUN[jj], PWY_prim[jj], PWY_all[jj])
}
st_matrix("PERM", OUT)
end

clear
svmat PERM
rename (PERM1 PERM2 PERM3 PERM4 PERM5 PERM6 PERM7) ///
       (k h shocknum b_perm p_perm p_wy_prim p_wy_all)
export delimited using "$root\WY_permutation_daily_placebo.csv", replace
tempfile wyplacebo
save `wyplacebo'
restore	
	
****************************************************
* MACHINE-READABLE PLACEBO COEFFICIENT TABLE
****************************************************
preserve

keep k h b_* se_* seboot_* cv_* cvirf_* prw_* nobs_* ///
     ub68_* lb68_* ub95_* lb95_* ubrw_* lbrw_*

reshape long ///
    b_ se_ seboot_ cv_ cvirf_ prw_ nobs_ ///
    ub68_ lb68_ ub95_ lb95_ ubrw_ lbrw_, ///
    i(k h) j(shock) string

rename *_ *

gen shocknum = ///
    1*(shock=="cmp") + ///
    2*(shock=="ofg") + ///
    3*(shock=="lsap") + ///
    4*(shock=="dfg")

gen str20 outcome_var = ""
gen str30 outcome     = ""
gen str30 unit        = ""

local i = 0
foreach y of local depvars {
    local ++i

    replace outcome_var = "`y'" ///
        if k==`i'

    replace outcome = `"`: word `i' of `titles''"' ///
        if k==`i'

    replace unit = `"`: word `i' of `units''"' ///
        if k==`i'
}

gen figure = cond(k<=2,1,2)
gen panel_row = cond(k<=2,k,k-2)

rename ///
    (se seboot cv cvirf prw) ///
    (se_nw se_boot cv_rw cv_irf p_rw)

gen G_clusters = $G_clusters
gen breps = `rwreps'
gen byte sig_rw = (p_rw<0.05) if !missing(p_rw)

merge 1:1 k h shocknum using `wyplacebo'
assert _merge==3
assert reldif(b, b_perm) < 1e-6
drop _merge b_perm

order ///
    figure panel_row ///
    outcome outcome_var unit ///
    shock shocknum ///
    h nobs ///
    b se_nw se_boot ///
    lb68 ub68 lb95 ub95 ///
    cv_rw lbrw ubrw ///
    cv_irf p_rw sig_rw ///
    p_perm p_wy_prim p_wy_all G_clusters breps
	format p_perm p_wy_prim p_wy_all %9.6f
	label variable p_perm    "Unadjusted randomization p-value (shocks permuted across FOMC events)"
	label variable p_wy_prim "Westfall-Young p-value; joint family 4 shocks x 4 outcomes x 5 windows (80)"
	label variable p_wy_all  "Westfall-Young p-value; family = `NR' responses per shock"
	
	
sort figure k shocknum h

format b se_* lb* ub* cv_* %12.6f
format p_rw %9.6f

label variable figure ///
    "1 = bank bonds and stocks; 2 = credit risk and macro FCI"

label variable panel_row ///
    "Panel row within figure"

label variable outcome ///
    "Outcome label"

label variable outcome_var ///
    "Outcome Stata variable"

label variable unit ///
    "Unit of response"

label variable shock ///
    "Shock: cmp, ofg, lsap, dfg; positive = easing"

label variable shocknum ///
    "Shock number: 1 CMP, 2 OFG, 3 LSAP, 4 DFG"

label variable h ///
    "Pre-event horizon in trading days (-1 to -5)"

label variable nobs ///
    "Number of observations in regression"

label variable b ///
    "Placebo LP coefficient"

label variable se_nw ///
    "Newey-West standard error, 5 lags"

label variable se_boot ///
    "Joint block wild-bootstrap standard error"

label variable lb68 ///
    "Lower 68% pointwise interval"

label variable ub68 ///
    "Upper 68% pointwise interval"

label variable lb95 ///
    "Lower 95% pointwise interval"

label variable ub95 ///
    "Upper 95% pointwise interval"

label variable cv_rw ///
    "95% max-t critical value; family = `NR' responses per shock"

label variable lbrw ///
    "Lower 95% max-t simultaneous band"

label variable ubrw ///
    "Upper 95% max-t simultaneous band"

label variable cv_irf ///
    "95% max-t critical value within one placebo IRF (`H1' horizons)"

label variable p_rw ///
    "Romano-Wolf stepdown p-value; family = `NR' responses per shock"

label variable sig_rw ///
    "1 if Romano-Wolf adjusted p-value is below 0.05"

label variable G_clusters ///
    "Number of 15-trading-day blocks"

label variable breps ///
    "Number of joint wild-bootstrap replications"

save "$root\IRF_coefficients_daily_FigureA5.dta", replace

export delimited using ///
    "$root\IRF_coefficients_daily_FigureA5.csv", ///
    replace datafmt

export delimited if figure==1 using ///
    "$root\Placebo_FigureA5a_coefficients.csv", ///
    replace datafmt

export delimited if figure==2 using ///
    "$root\Placebo_FigureA5b_coefficients.csv", ///
    replace datafmt

* Excel workbook
capture erase ///
    "$root\IRF_coefficients_daily_FigureA5.xlsx"

export excel using ///
    "$root\IRF_coefficients_daily_FigureA5.xlsx", ///
    sheet("Coefficients") ///
    firstrow(variables) replace

* Codebook sheet
describe, replace clear
keep position name type format varlab
rename varlab description

capture export excel using ///
    "$root\IRF_coefficients_daily_FigureA5.xlsx", ///
    sheet("Codebook") ///
    firstrow(variables) sheetmodify

if _rc {
    export excel using ///
        "$root\IRF_coefficients_daily_FigureA5_codebook.xlsx", ///
        sheet("Codebook") ///
        firstrow(variables) replace
}

restore

****************************************************
* TEXT CODEBOOK / README
****************************************************
file open cb using ///
    "$root\IRF_coefficients_daily_FigureA5_README.txt", ///
    write replace

file write cb ///
    "Daily pre-event placebo LP coefficient tables" _n ///
    "Fed G-J shocks; positive values denote monetary easing." _n _n ///
    "One row per outcome x shock x placebo horizon." _n ///
    "figure      : 1 = bank bond yields and bank stocks; 2 = credit risk and macro FCI" _n ///
    "outcome     : outcome label; outcome_var is the Stata variable" _n ///
    "unit        : unit of the dependent variable" _n ///
    "shock       : cmp, ofg, lsap, dfg" _n ///
    "h           : pre-event horizon in trading days (-1 to -5)" _n ///
    "              h=-j measures the cumulative change from t-j-1 through t-1" _n ///
    "nobs        : number of observations in the regression" _n ///
    "b           : placebo LP coefficient" _n ///
    "se_nw       : Newey-West standard error with 5 lags" _n ///
    "se_boot     : joint block wild-bootstrap standard error" _n ///
    "lb68/ub68   : 68% pointwise interval based on se_boot" _n ///
    "lb95/ub95   : 95% pointwise interval based on se_boot" _n ///
    "cv_rw       : 95% max-t critical value over `NR' responses per shock" _n ///
    "lbrw/ubrw   : 95% max-t simultaneous band" _n ///
    "p_rw        : Romano-Wolf stepdown adjusted p-value over the same family" _n ///
    "sig_rw      : 1 if p_rw < 0.05" _n ///
    "cv_irf      : within-one-IRF max-t critical value over `H1' placebo horizons" _n ///
    "G_clusters  : number of 15-trading-day blocks" _n ///
    "breps       : `rwreps' common-weight Rademacher bootstrap replications" _n ///
    "p_perm      : unadjusted randomization p-value (shocks permuted jointly across FOMC events)" _n ///
    "p_wy_prim   : Westfall-Young stepdown p-value, cross-shock focal-horizon family (4 shocks x 4 outcomes x h=1,15; 32 hypotheses)" _n ///
	"p_wy_all    : Westfall-Young stepdown p-value, within-shock full-horizon family (4 outcomes x h=0,...,15; 64 hypotheses per shock)" _n ///
	"Both p_wy columns use the same 1,999 joint permutations of shock vectors across included FOMC event dates." _n ///
	"Statistics are absolute coefficients divided by their coefficient-specific standard deviations across permutations." _n ///
	"Stepdown p-values use maxima over remaining hypotheses, the (1 + exceedances)/2,000 correction, and monotonicity adjustment." _n ///
	"The two families are not nested; differences between their p-values do not isolate adjustment across shocks." _n ///
    "controls    : outcome levels and macro controls dated t-j-2 and t-j-3 (before the window)" _n
file close cb

****************************************************
* GRAPHS
****************************************************
local yopt1 yscale(range(-10 10)) ///
    ylabel(-10(5)10)

local yopt2 yscale(range(-10 10)) ///
    ylabel(-10(5)10)

local yopt3 yscale(range(-10 10)) ///
    ylabel(-10(5)10)

local yopt4 yscale(range(-.1 .1)) ///
    ylabel(-.1(.05).1, format(%4.2f))

forvalues k=1/`K' {

    local rowtitle : word `k' of `titles'
    local unit     : word `k' of `units'

    * Days title on the bottom row only
    local xt = cond(`k'==`K',"Days","")

    local s = 0

    foreach v in cmp ofg lsap dfg {

        local ++s
        local col : word `s' of ///
            navy forest_green maroon dkorange

        local lab : word `s' of ///
            CMP OFG LSAP DFG

        if `s'==1 {
            local ttl "`rowtitle' - `lab'"
            local yt  "`unit'"
        }
        else {
            local ttl "`lab'"
            local yt  ""
        }

        twoway ///
            (rarea ub95_`v' lb95_`v' h if k==`k', ///
                color(gs12%30)) ///
            (rarea ub68_`v' lb68_`v' h if k==`k', ///
                color(gs8%50)) ///
            (line ubrw_`v' h if k==`k', ///
                lcolor(black) ///
                lwidth(medthin) ///
                lpattern(dash)) ///
            (line lbrw_`v' h if k==`k', ///
                lcolor(black) ///
                lwidth(medthin) ///
                lpattern(dash)) ///
            (line b_`v' h if k==`k', ///
                lcolor(`col') ///
                lwidth(medthick)), ///
            title("`ttl'") ///
            `yopt`k'' ///
            xtitle("`xt'") ///
            ytitle("`yt'") ///
            xlabel(-5(1)-1) ///
            xscale(range(-5 -1) noextend) ///
            legend(off) ///
            yline(0, ///
                lcolor(black) ///
                lwidth(medthin) ///
                lpattern(solid)) ///
            name(g_`v'_`k', replace)
    }
}

****************************************************
* FINAL COMBINED FIGURES
****************************************************

* Figure 1: bank bond yields and bank stocks
graph combine ///
    g_cmp_1 g_ofg_1 g_lsap_1 g_dfg_1, ///
    cols(4) ///
    ycommon xcommon ///
    imargin(vsmall) ///
    graphregion(color(white)) ///
    name(row1, replace)

graph combine ///
    g_cmp_2 g_ofg_2 g_lsap_2 g_dfg_2, ///
    cols(4) ///
    ycommon xcommon ///
    imargin(vsmall) ///
    graphregion(color(white)) ///
    name(row2, replace)

graph combine ///
    row1 row2, ///
    cols(1) ///
    imargin(tiny) ///
    graphregion(color(white)) ///
    name(finalgraph1, replace)

graph export ///
    "$root\IRFs_Placebo_Market_Prices_Daily_RW_FigureA5.png", ///
    replace width(6000)

* Figure 2: credit risk and macro FCI
graph combine ///
    g_cmp_3 g_ofg_3 g_lsap_3 g_dfg_3, ///
    cols(4) ///
    ycommon xcommon ///
    imargin(vsmall) ///
    graphregion(color(white)) ///
    name(row3, replace)

graph combine ///
    g_cmp_4 g_ofg_4 g_lsap_4 g_dfg_4, ///
    cols(4) ///
    ycommon xcommon ///
    imargin(vsmall) ///
    graphregion(color(white)) ///
    name(row4, replace)

graph combine ///
    row3 row4, ///
    cols(1) ///
    imargin(tiny) ///
    graphregion(color(white)) ///
    name(finalgraph2, replace)

graph export ///
    "$root\IRFs_Placebo_CreditRisk_MacroFCI_Daily_RW_FigureA5.png", ///
    replace width(6000)

