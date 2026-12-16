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

foreach cc in ffr fg lsap {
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
* A. Stocks (already in percent)
*-------------------------------*
foreach var of varlist ///
    bankstocks stocks ///
    bankstocks_de bankstocks_fr ///
    bankstocks_it bankstocks_es {

    forvalues h=0/`hmax' {

        gen `var'`h' = ///
            100*(log(f`h'.`var') - log(l.`var'))

        label variable `var'`h' "`var', h=`h'"
    }
}



*-------------------------------*
* B. Exchange rate (log → percent)
*-------------------------------*
foreach var of varlist lusdeur {

    forvalues h = 0/`hmax' {
        gen `var'`h' = 100 * (f`h'.`var' - l.`var')
        label variable `var'`h' "`var' (%), h=`h'"
    }
}


*-------------------------------*
* C. Bond yields (→ basis points)
*-------------------------------*
foreach var of varlist ///
    bankbondyields bankbondyields_sen bankbondyields_sub ///
    bankbonds_de bankbonds_fr bankbonds_it bankbonds_es ///
    fed2yr fed5yr fed10yr ///
    ea2yr ea5yr ea10yr ///
    NFCbondyields {

    forvalues h = 0/`hmax' {
        gen `var'`h' = 100 * (f`h'.`var' - l.`var')
        label variable `var'`h' "`var' (bp), h=`h'"
    }
}

*-------------------------------*
* D1. Credit risk and bank health
*     (express in percentage points)
*-------------------------------*
foreach var of varlist ///
    edf_ea ///
    healthgtpcadaily {

    forvalues h = 0/`hmax' {
        gen `var'`h' = 100*(f`h'.`var' - l.`var')
        label variable `var'`h' "`var' (pp), h=`h'"
    }
}

*-------------------------------*
* D2. Other level variables
*-------------------------------*
foreach var of varlist ///
    dtd_ea cds5yr macrofci NFC_edf {

    forvalues h = 0/`hmax' {
        gen `var'`h' = f`h'.`var' - l.`var'
        label variable `var'`h' "`var', h=`h'"
    }
}
****************************************************
* CHECK HORIZON VARIABLES
****************************************************

foreach h of numlist 0/15 {

    quietly count if !missing(bankbondyields`h')
    di "bankbondyields`h' nonmissing = " r(N)

    quietly count if !missing(bankstocks`h')
    di "bankstocks`h' nonmissing = " r(N)
}



****************************************************
* COUNTRY-LEVEL VARIABLES
****************************************************

* bank bonds (bp)

local bonds_ctry ///
    bankbondyields0 bankbondyields1 ///
    bankbonds_de0 bankbonds_de1 ///
    bankbonds_fr0 bankbonds_fr1 ///
    bankbonds_it0 bankbonds_it1 ///
    bankbonds_es0 bankbonds_es1


* bank equity (percent)

local equity_ctry ///
    bankstocks0 bankstocks1 ///
    bankstocks_de0 bankstocks_de1 ///
    bankstocks_fr0 bankstocks_fr1 ///
    bankstocks_it0 bankstocks_it1 ///
    bankstocks_es0 bankstocks_es1


label variable ffr "FFR"
label variable fg "FG"
label variable lsap "LSAP"




****************************************************
* SWANSON THREE-FACTOR ESTIMATION SAMPLE
****************************************************
gen byte post = ///
    inrange(date, td(01oct2008), td(30jun2019)) ///
    & excluded_event==0

assert post==0 if excluded_event==1

count if post==1
di "Daily observations in Swanson estimation sample = " r(N)

****************************************************
* SWANSON FACTOR SIGN ORIENTATION
* Retain original standardized units
* Imported factors: positive = tightening
* Estimation factors: positive = easing
****************************************************
gen double ffr_ease  = -ffr
gen double fg_ease   = -fg
gen double lsap_ease = lsap

********** sign check ******************************
list date ffr fg lsap ffr_ease fg_ease lsap_ease ///
    if inlist(date, td(18mar2009), td(19jun2013), ///
                   td(18sep2013), td(21sep2011)), noobs


****************************************************
* 2. CREATE LAG VARIABLES
****************************************************

* shock lags
foreach v in ffr_ease fg_ease lsap_ease {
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
* BLOCK IDENTIFIER FOR WILD BOOTSTRAP
* block length = maximum LP horizon
****************************************************
sort time_td
capture drop block_id
gen block_id = floor((time_td + `block' - 1)/`block')

****************************************************
* SAVE FULL DATA                    
****************************************************
tempfile fulldata
save `fulldata'

****************************************************
* VARIABLE LISTS
****************************************************
local base ///
    ffr_ease ///
    fg_ease ///
    lsap_ease
local lags ///
    L1_ffr_ease L2_ffr_ease ///
    L1_fg_ease L2_fg_ease ///
    L1_lsap_ease L2_lsap_ease
local macro L1_ADS L2_ADS L1_usdeur L2_usdeur

****************************************************
* RANDOMIZATION INFERENCE: PERMUTE SHOCKS ACROSS FOMC EVENTS
****************************************************
use `fulldata', clear
sort time_td

local depvars bankbondyields bankstocks edf_ea macrofci
local K : word count `depvars'
local H1 = `hmax' + 1
local permreps = 1999
local primh 1 15                     // pre-specified primary horizons

****************************************************
* CHECK AND DEFINE THE PERMUTATION EVENT POOL
****************************************************
count if post==1 & FOMC!=1 & ///
    (ffr_ease!=0 | fg_ease!=0 | lsap_ease!=0)

di "Non-zero Swanson factor days outside FOMC dates = " r(N)

capture drop ev
gen byte ev = post==1 & FOMC==1 & ///
    (ffr_ease!=0 | fg_ease!=0 | lsap_ease!=0)

assert ev==0 if excluded_event==1

count if ev==1
local Nevents = r(N)
di "Included FOMC events used for permutation = `Nevents'"

assert `Nevents' > 1
list date if ev==1, noobs
local ylist
local yllist
foreach y of local depvars {
    forvalues h = 0/`hmax' {
        local ylist `ylist' `y'`h'
    }
    local yllist `yllist' L1_`y' L2_`y'
}

mata:
mata clear

// all LPs; column order: outcome k (outer), horizon h, shock s (inner)
real rowvector lp_all(real matrix sh, real matrix Y, real matrix YL,
                      real matrix M, real colvector post,
                      real scalar K, real scalar H1)
{
    real matrix L1, L2, X, XX
    real colvector y, ok
    real rowvector B
    real scalar n, k, h, c
    n  = rows(sh)
    L1 = J(1, 3, .) \ sh[|1,1 \ n-1,3|]
    L2 = J(2, 3, .) \ sh[|1,1 \ n-2,3|]
    B  = J(1, K*H1*3, .)
    c  = 0
    for (k = 1; k <= K; k++) {
        X = sh, YL[., (2*k-1)..(2*k)], L1, L2, M, J(n, 1, 1)   // shocks first
        for (h = 1; h <= H1; h++) {
            y  = Y[., (k-1)*H1 + h]
            ok = selectindex(post :& (rowmissing((y, X)) :== 0))
            XX = X[ok, .]
            B[|c+1 \ c+3|] = (invsym(cross(XX, XX)) * cross(XX, y[ok]))[1..3]'
            c = c + 3
        }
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

sh   = st_data(., "ffr_ease fg_ease lsap_ease")
Y    = st_data(., st_local("ylist"))
YL   = st_data(., st_local("yllist"))
M    = st_data(., "L1_ADS L2_ADS L1_usdeur L2_usdeur")
post = st_data(., "post")
evix = selectindex(st_data(., "ev"))
K  = strtoreal(st_local("K")); H1 = strtoreal(st_local("H1"))
R  = strtoreal(st_local("permreps"))

B0 = lp_all(sh, Y, YL, M, post, K, H1)
BP = J(R, cols(B0), .)
rseed(12345)
for (r = 1; r <= R; r++) {
    shp = sh
    shp[evix, .] = sh[evix[jumble(1::rows(evix))], .]   // permute event vectors jointly
    BP[r, .] = lp_all(shp, Y, YL, M, post, K, H1)
    if (mod(r, 200) == 0) printf("perm %f\n", r)
}

sdp  = sqrt(diagonal(variance(BP)))'
TP   = abs(BP) :/ sdp
TOBS = abs(B0) :/ sdp

PUN  = J(1, cols(B0), .)
for (j = 1; j <= cols(B0); j++) PUN[j] = (1 + sum(TP[., j] :>= TOBS[j])) / (R + 1)

// primary family: 3 shocks x 4 outcomes x primary horizons
hp   = strtoreal(tokens(st_local("primh")))
prim = J(1, 0, .)
for (k = 1; k <= K; k++) for (i = 1; i <= cols(hp); i++) for (s = 1; s <= 3; s++)
    prim = prim, ((k-1)*H1 + hp[i])*3 + s
PWY_prim = J(1, cols(B0), .)
PWY_prim[prim] = rw_p(TOBS[prim], TP[., prim])

// per shock: all outcomes x all horizons
PWY_all = J(1, cols(B0), .)
for (s = 1; s <= 3; s++) {
    idx = s :+ 3 :* (0..(K*H1-1))
    PWY_all[idx] = rw_p(TOBS[idx], TP[., idx])
}

// output: k h s b p_unadj p_WY_primary p_WY_all
OUT = J(cols(B0), 7, .)
for (j = 1; j <= cols(B0); j++) {
    s = mod(j-1, 3) + 1; kh = floor((j-1)/3)
    OUT[j, .] = (floor(kh/H1) + 1, mod(kh, H1), s, B0[j], PUN[j], PWY_prim[j], PWY_all[j])
}
st_matrix("PERM", OUT)
end

preserve
clear
svmat PERM
rename (PERM1 PERM2 PERM3 PERM4 PERM5 PERM6 PERM7) ///
       (outcome h shock b p_unadj p_wy_primary p_wy_all)
label define outc 1 "Bank bond yields" 2 "Bank stocks" 3 "Credit risk" 4 "Macro FCI"
label define shk  1 "FFR" 2 "FG" 3 "LSAP"
label values outcome outc
label values shock shk
list outcome shock h b p_unadj p_wy_primary if !missing(p_wy_primary), sepby(outcome)
export delimited using "$root\WY_permutation_FigureA3_daily.csv", replace
restore

****************************************************
* SETUP
****************************************************
use `fulldata', clear
sort time_td

local depvars bankbondyields bankstocks edf_ea macrofci
local titles  `" "Bank bond yields" "Bank stocks" "Credit risk" "Macro FCI" "'
local units   `" "Basis points" "Percent" "Percentage points" "Index points" "'
local K  : word count `depvars'
local S  = 3
local H1 = `hmax' + 1
local rwreps = 2000
set seed `bseed'

****************************************************
* MATA FUNCTIONS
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
    X   = X, J(rows(X), 1, 1)
    u   = st_data(., uvar, touse)
    bid = st_data(., bvar, touse)
    Q   = invsym(cross(X, X))
    b   = Q * cross(X, y)
    C   = (X * Q[., 1..nshock]) :* u
    g   = J(G, nshock, 0)
    for (i = 1; i <= rows(C); i++) g[bid[i], .] = g[bid[i], .] + C[i, .]
    D   = D, g
    BH  = BH, b[1..nshock]'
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

real scalar maxt_cv(real matrix Ts, real scalar level)
{
    real colvector m
    m = sort(rowmax(Ts), 1)
    return(m[ceil(level * rows(m))])
}
end

****************************************************
* ESTIMATE ALL LPs (K x H1 regressions)
****************************************************
capture drop bid
egen bid = group(block_id) if post==1
quietly summarize bid
local G = r(max)
global G_clusters = `G'

mata: D = J(`G', 0, .); BH = J(1, 0, .); SENW = J(1, 0, .); NOBS = J(1, 0, .)

foreach y of local depvars {
    local ylags L1_`y' L2_`y'
    local xvars `base' `ylags' `lags' `macro'     // shocks FIRST (cols 1-3)
    forvalues h = 0/`hmax' {
        capture drop _touse _uhat
        gen byte _touse = (post==1)
        markout _touse `y'`h' `xvars' bid

        quietly newey2 `y'`h' `xvars' if _touse, lag(5) force
        matrix nw = (_se[ffr_ease], _se[fg_ease], _se[lsap_ease])
        mata: SENW = SENW, st_matrix("nw")

        quietly regress `y'`h' `xvars' if _touse
        mata: NOBS = NOBS, J(1, `S', `e(N)')
        predict double _uhat if _touse, resid

        mata: rw_collect("`y'`h'", "`xvars'", "_touse", "_uhat", "bid", `G', `S')
        di "Collected `y' h=`h'"
    }
}

****************************************************
* JOINT BLOCK WILD BOOTSTRAP + ROMANO-WOLF
* column order: outcome k (outer), horizon h, shock s (inner)
****************************************************
mata:
R  = strtoreal(st_local("rwreps"))
S  = strtoreal(st_local("S")); K = strtoreal(st_local("K"))
H1 = strtoreal(st_local("H1"))
G  = rows(D)
W  = 2 * (runiform(R, G) :>= 0.5) :- 1
Ds = W * D
SEB  = sqrt(colsum(Ds:^2) / R)
T    = abs(Ds) :/ SEB
TOBS = abs(BH) :/ SEB

CV  = J(1, cols(BH), .)
PRW = J(1, cols(BH), .)
for (s = 1; s <= S; s++) {
    idx = s :+ S :* (0..(K*H1-1))
    CV[idx]  = J(1, K*H1, maxt_cv(T[., idx], 0.95))
    PRW[idx] = rw_p(TOBS[idx], T[., idx])
    printf("shock %f: max-t cv over %f responses = %6.3f\n", s, K*H1, CV[idx[1]])
}
CVI = J(1, cols(BH), .)
for (s = 1; s <= S; s++) {
    for (k = 1; k <= K; k++) {
        idk = s :+ S :* (((k-1)*H1) :+ (0..(H1-1)))
        CVI[idk] = J(1, H1, maxt_cv(T[., idk], 0.95))
    }
}

M = J(K*H1, 2 + 7*S, .)
r = 0
for (k = 1; k <= K; k++) {
    for (h = 0; h < H1; h++) {
        r++
        M[r, 1] = k; M[r, 2] = h
        for (s = 1; s <= S; s++) {
            j = ((k-1)*H1 + h)*S + s
            M[r, (2+(s-1)*7+1)..(2+s*7)] = (BH[j], SENW[j], SEB[j], CV[j], CVI[j], PRW[j], NOBS[j])
        }
    }
}
st_matrix("RES", M)
end

local cn k h
foreach v in ffr fg lsap {
    local cn `cn' b_`v' se_`v' seboot_`v' cv_`v' cvirf_`v' prw_`v' nobs_`v'
}
matrix colnames RES = `cn'
clear
svmat RES, names(col)

****************************************************
* BANDS
****************************************************
scalar z68 = invnormal(0.84)
scalar z95 = invnormal(0.975)
foreach v in ffr fg lsap {
    gen ub68_`v' = b_`v' + z68*seboot_`v'
    gen lb68_`v' = b_`v' - z68*seboot_`v'
    gen ub95_`v' = b_`v' + z95*seboot_`v'
    gen lb95_`v' = b_`v' - z95*seboot_`v'
    gen ubrw_`v' = b_`v' + cv_`v'*seboot_`v'      // replaces Bonferroni
    gen lbrw_`v' = b_`v' - cv_`v'*seboot_`v'
    gen ratio_`v' = seboot_`v'/se_`v'
}
summarize ratio_*
export delimited k h b_* prw_* using "$root\RW_pvalues_FigureA3_daily.csv", replace

****************************************************
* STORE COEFFICIENTS
****************************************************
preserve
keep k h b_* se_* seboot_* cv_* cvirf_* prw_* nobs_* ///
     ub68_* lb68_* ub95_* lb95_* ubrw_* lbrw_*
reshape long b_ se_ seboot_ cv_ cvirf_ prw_ nobs_ ///
             ub68_ lb68_ ub95_ lb95_ ubrw_ lbrw_, i(k h) j(shock) string
rename *_ *

gen shocknum = 1*(shock=="ffr") + 2*(shock=="fg") + 3*(shock=="lsap")
gen str20 outcome_var = ""
gen str20 outcome     = ""
gen str20 unit        = ""
local i = 0
foreach y of local depvars {
    local ++i
    replace outcome_var = "`y'"                         if k==`i'
    replace outcome     = `"`: word `i' of `titles''"'  if k==`i'
    replace unit        = `"`: word `i' of `units''"'   if k==`i'
}
gen figure    = cond(k<=2, 1, 2)
gen panel_row = cond(k<=2, k, k-2)
rename (se seboot cv cvirf prw) (se_nw se_boot cv_rw cv_irf p_rw)
gen G_clusters = $G_clusters
gen breps      = `rwreps'

* Merge permutation p-values, if available
capture confirm file ///
    "$root\WY_permutation_FigureA3_daily.csv"

if !_rc {
    tempfile irf
    rename k outcome_k
    save `irf'

    import delimited using ///
        "$root\WY_permutation_FigureA3_daily.csv", clear

    capture confirm string variable outcome
    if !_rc {
        * Outcome and shock labels exported as text
        gen outcome_k = ///
            1*(outcome=="Bank bond yields") + ///
            2*(outcome=="Bank stocks") + ///
            3*(outcome=="Credit risk") + ///
            4*(outcome=="Macro FCI")

        gen shocknum = ///
            1*(shock=="FFR") + ///
            2*(shock=="FG") + ///
            3*(shock=="LSAP")
    }
    else {
        * Outcome and shock identifiers exported numerically
        rename outcome outcome_k
        rename shock shocknum
    }

    assert inrange(outcome_k, 1, 4)
    assert inrange(shocknum, 1, 3)

    keep outcome_k h shocknum p_unadj p_wy_primary p_wy_all

    rename (p_unadj p_wy_primary p_wy_all) ///
           (p_perm p_wy_prim p_wy_all)

    merge 1:1 outcome_k h shocknum using `irf'
    assert _merge==3
    drop _merge

    rename outcome_k k
}
    

gen byte sig_rw = (p_rw < 0.05) if !missing(p_rw)

order figure panel_row outcome outcome_var unit shock shocknum h nobs ///
      b se_nw se_boot lb68 ub68 lb95 ub95 cv_rw lbrw ubrw cv_irf p_rw sig_rw
capture order p_perm p_wy_prim p_wy_all, after(sig_rw)
sort figure k shocknum h
format b se_* lb* ub* cv_* %12.6f
export delimited using "$root\IRF_coefficients_FigureA3_daily.csv", replace datafmt
export delimited if figure==1 using "$root\FigureA3a_coefficients.csv", replace datafmt
export delimited if figure==2 using "$root\FigureA3b_coefficients.csv", replace datafmt
save "$root\IRF_coefficients_FigureA3_daily.dta", replace
restore

****************************************************
* CODEBOOK
****************************************************
file open cb using "$root\IRF_coefficients_FigureA3_README.txt", write replace
file write cb "IRF coefficient tables (daily LP, Swanson three-factor shocks), Figure A.3" _n ///
 "One row per figure x outcome x shock x horizon." _n _n ///
 "figure      : 1 = bank bond yields & bank stocks (A.3a); 2 = credit risk & macro FCI (A.3b)" _n ///
 "outcome     : outcome (unit in 'unit'); outcome_var = Stata variable" _n ///
 "shock       : ffr, fg, lsap (Swanson factors); positive = easing" _n ///
 "h           : horizon in trading days; cumulative change y(t+h) - y(t-1)" _n ///
 "nobs        : observations in the regression" _n ///
 "b           : LP coefficient" _n ///
 "se_nw       : Newey-West SE (5 lags)" _n ///
 "se_boot     : block wild bootstrap SE (15-trading-day blocks)" _n ///
 "lb68/ub68, lb95/ub95 : pointwise intervals, b -/+ z*se_boot" _n ///
 "cv_rw, lbrw/ubrw     : 95% max-t (sup-t) band, FWER over 64 responses (4 outcomes x 16 horizons) per shock" _n ///
 "cv_irf      : 95% max-t critical value within one IRF (16 horizons), information only" _n ///
 "p_rw        : Romano-Wolf stepdown p-value, same family of 64 responses per shock" _n ///
 "sig_rw      : 1 if p_rw < 0.05" _n ///
 "p_perm      : unadjusted randomization p-value (shocks permuted jointly across FOMC events)" _n ///
 "p_wy_prim   : Westfall-Young stepdown p-value, cross-shock focal-horizon family (4 shocks x 4 outcomes x h=1,15; 32 hypotheses)" _n ///
 "p_wy_all    : Westfall-Young stepdown p-value, within-shock full-horizon family (4 outcomes x h=0,...,15; 64 hypotheses per shock)" _n ///
 "Both p_wy columns use the same 1,999 joint permutations of shock vectors across included FOMC event dates." _n ///
 "Statistics are absolute coefficients divided by their coefficient-specific standard deviations across permutations." _n ///
 "Stepdown p-values use maxima over remaining hypotheses, the (1 + exceedances)/2,000 correction, and monotonicity adjustment." _n ///
 "The two families are not nested; differences between their p-values do not isolate adjustment across shocks." _n ///
 "G_clusters  : number of 15-trading-day blocks; breps = bootstrap replications" _n
file close cb

****************************************************
* GRAPHS
****************************************************
local yopt1 yscale(range(-20 30)) ylabel(-20(10)30)
local yopt2 yscale(range(-20 30)) ylabel(-20(10)30)
local yopt3
local yopt4 yscale(range(-.1 .1)) ylabel(-.1(.05).1, format(%4.2f))

forvalues k = 1/`K' {
    local rowtitle : word `k' of `titles'
    local unit     : word `k' of `units'
    local xt = cond(`k'==`K', "Days", "")
    local s = 0
    foreach v in ffr fg lsap {
        local ++s
        local col : word `s' of navy forest_green maroon
        local lab : word `s' of FFR FG LSAP
        if `s'==1 {
            local ttl "`rowtitle' - `lab'"
            local yt  "`unit'"
        }
        else {
            local ttl "`lab'"
            local yt  ""
        }
        twoway ///
         (rarea ub95_`v' lb95_`v' h if k==`k', color(gs12%30)) ///
         (rarea ub68_`v' lb68_`v' h if k==`k', color(gs8%50)) ///
         (line ubrw_`v' h if k==`k', lcolor(black) lwidth(medthin) lpattern(dash)) ///
         (line lbrw_`v' h if k==`k', lcolor(black) lwidth(medthin) lpattern(dash)) ///
         (line b_`v'    h if k==`k', lcolor(`col') lwidth(medthick)), ///
         title("`ttl'") `yopt`k'' ///
         xtitle("`xt'") ytitle("`yt'") legend(off) ///
         yline(0, lcolor(black) lwidth(medthin) lpattern(solid)) ///
         name(g_`v'_`k', replace)
    }
}

graph combine g_ffr_1 g_fg_1 g_lsap_1, cols(3) ycommon xcommon imargin(vsmall) graphregion(color(white)) name(row1, replace)
graph combine g_ffr_2 g_fg_2 g_lsap_2, cols(3) ycommon xcommon imargin(vsmall) graphregion(color(white)) name(row2, replace)
graph combine row1 row2, cols(1) imargin(tiny) graphregion(color(white)) name(finalgraph1, replace)
graph export "$root\IRFs_Market_Prices_Daily_FigureA3.png", replace width(6000)

graph combine g_ffr_3 g_fg_3 g_lsap_3, cols(3) ycommon xcommon imargin(vsmall) graphregion(color(white)) name(row3, replace)
graph combine g_ffr_4 g_fg_4 g_lsap_4, cols(3) ycommon xcommon imargin(vsmall) graphregion(color(white)) name(row4, replace)
graph combine row3 row4, cols(1) imargin(tiny) graphregion(color(white)) name(finalgraph2, replace)
graph export "$root\IRFs_CreditRisk_MacroFCI_Daily_FigureA3.png", replace width(6000)
