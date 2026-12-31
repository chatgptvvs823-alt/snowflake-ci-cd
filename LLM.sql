-- Task Specific Function

---Returns the extracted content from a document on a Snowflake stage (Server side encryption) as an OBJECT that contains JSON-encoded objects as strings. 

-- This function supports 2 types of extractions, Optical Character Recognition (OCR) (Text-heavy) and layout (Table format, Layout element).

-- 100MB/300 Page max, Supported PDF, PPTX, DOCX


 ---recommended for quick, high-quality text extraction
    
     SELECT AI_PARSE_DOCUMENT (
    TO_FILE('@"LA_DB"."LA_SCHEMA"."LLM"/table.pdf'),
    {'mode': 'OCR' , 'page_split': true}) AS OCR,

 --preferred choice for most use cases, especially for complex documents
    
    SELECT AI_PARSE_DOCUMENT (
    TO_FILE('@"LA_DB"."LA_SCHEMA"."LLM"/table.pdf'),
    {'mode': 'LAYOUT' , 'page_split': true}) AS LAYOUT;
    

    
-- Translates the given input text from one supported language to another.

SELECT SNOWFLAKE.CORTEX.TRANSLATE( 'Hello dear student','en','es');



-- Classifies free-form text into categories that you provide.


SELECT SNOWFLAKE.CORTEX.AI_CLASSIFY('Exploring new cuisines is my favorite hobby', ['cooking', 'travel', 'hobbies' ]);




-- General Purpose Function, Given a prompt, generates a response (completion) using your choice of supported language model.


SELECT SNOWFLAKE.CORTEX.AI_COMPLETE('llama3-8b', 'How many planets are in Solar system?');


SELECT SNOWFLAKE.CORTEX.AI_COMPLETE('deepseek-r1', 'How many planets are in the Solar system?');











